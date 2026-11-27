# Salty — Feature Designs

Fleshed-out, actionable plans for larger features. Written against the current architecture
(SwiftUI + SQLiteData/GRDB, `RecipeListQueryBuilder`, the `recipeCategory`/`recipeTag`
junction pattern, `RecipeToHtml`/`HTMLExportOptions`, and the shared-DB story with SaltyKMP).

**Status:** Meal Planner, Cookbook, and Smart Lists are *not* implemented — those sections are
plans. **Chef View v1 is built** (all three phases); its section is now history plus the v2
backlog. **Chef Live Activity** (Lock Screen, Dynamic Island): phases 1–2 built, phase 3 onward
planned below — Live Activity only for v1; Home Screen widgets deliberately deferred; Apple HomeView unconfirmed. **Shopping
Lists are built and synced end to end** (Swift client, SaltyKMP client, and Salty Server). That
section is history and rationale, not a plan.

## Cross-cutting concerns (read once, applies to all of them)

These decisions recur in every feature below, so settle them up front.

- **Migrations — a three-tier decision, not a binary.** All three features introduce *new*
  tables. Which migration mechanism to use depends on how far we ever want this data to
  travel. **Decide this per feature up front**, because retrofitting parity later means
  reconciling two independently-authored `CREATE TABLE`s.
  1. **Swift-only, never synced, KMP never touches it** → a plain GRDB migration
     (`"0005: …"` in `saltyMigrator()` in `Schema.swift`) is fine. SaltyKMP only mirrors base
     migrations 0001–0004 and does `SELECT *` on the *shared* recipe tables, so an extra
     table it never queries sits harmlessly in the shared file.
  2. **Schema/database parity with the Compose app (even with *no* KMP UI yet)** → create the
     table through the shared `saltyMigration` ledger (`saltySharedMigrations`) with a
     mirrored `id` in KMP's `SHARED_MIGRATIONS`, so *both* apps run the **same**
     `CREATE TABLE` exactly once per DB, whoever opens it first. This is the case the "at
     least database parity even without UI" goal points to. Doing it via a Swift-only GRDB
     migration instead risks **schema drift** (column order/types/defaults/index names
     differing from KMP's later independent definition), which breaks positional `SELECT *`
     decoding and shared raw-SQL assumptions.
  3. **Actual data sync to Salty Server / cross-device** → everything in tier 2, **plus** the
     sync layer must learn the tables (see the Sync bullet). This is where the real cost is.
  Denormalizing onto `recipe` (adding a column) is a *separate* axis that always requires the
  shared ledger regardless of tier, because it mutates a shared base table.
  **Recommendation:** default these features to **tier 2** — create the tables via the shared
  ledger with mirrored KMP ids from day one, even before KMP surfaces any UI. It's nearly free
  now and preserves the option to sync later; tier 1 only if we're confident the data is
  permanently local-and-Swift-only (arguably none of these three qualify).
- **Sync (tier 3).** `SaltySyncService`/`RecipeSyncReconciler` currently reconcile recipes +
  images + courses/categories/tags, and Salty Server syncs that set. New tables will **not**
  sync until explicitly added to *both* the server's sync protocol and the client reconcilers —
  a real, separate workstream, not a schema tweak. To keep that door open cheaply, give every
  new table a `lastModifiedDate`. Treat turning sync on as an explicit later phase; treat
  *being ready for it* (tier-2 schema + `lastModifiedDate`) as part of each feature's MVP.

  **How deletions actually propagate — no tombstones needed.** An earlier draft of this bullet
  called for tombstones/soft-deletes. That was wrong for this codebase: deletions are already
  handled by **absence-inference against a complete manifest**, disambiguated by a per-device
  `lastSyncDate` watermark. See the Shopping Lists section for the full derivation; the short
  version is:
  - The watermark is **server-authoritative** and advances only on
    `POST /api/recipes/sync/complete`, so a failed sync leaves it untouched.
  - A record whose `lastModified` is newer than the watermark cannot have been deleted by the
    server (the server never saw it) → **upload**. Older than the watermark and now missing on
    one side → it was genuinely deleted → **propagate the delete**.
  - Therefore "delete something nobody else changed, and it stays deleted" already works with
    no extra table.
  The cost is that the effective rule is *"any remote change since my last sync wins"*, not
  *"the newer of the edit and the delete wins"* — a remote edit that predates your delete but
  syncs after it will still resurrect the record. **Accepted.** Recording delete timestamps to
  do better is the only thing a tombstone would buy, and it isn't worth the table plus its
  garbage collection.
- **Referential integrity.** Follow the existing junction pattern: `id` (UUIDV7 text PK),
  FK columns `.notNull().indexed().references("recipe", onDelete: .cascade)`. This means a
  deleted recipe silently drops out of meals/cookbooks/smart-list membership tables — which
  is the desired behavior for saved collections *locally* (smart lists are dynamic anyway).
  Caveat for tier 3: `onDelete: .cascade` handles the *local* consequence of a recipe delete,
  but does **not** by itself propagate a *membership* delete (e.g. removing a recipe from a
  cookbook) across devices. Note the existing `recipeCategory`/`recipeTag` junctions dodge this
  by never syncing as first-class rows at all — they ride along as `categoryIds`/`tagIds` arrays
  on the recipe payload, and the download path deletes and re-inserts them wholesale. A junction
  change only propagates if `recipe.lastModifiedDate` also moved. Any new membership table should
  either follow that embed-in-the-parent pattern or get its own `lastModifiedDate` and its own
  reconciliation — it will not work by itself.
- **Sidebar integration.** The sidebar uses string IDs with a prefix scheme
  (`allRecipesID = "0"`, `cat_`, `course_`, `tag_`) in `RecipeNavigationSplitViewModel`.
  Each feature adds a new prefix (`meal_`, `plan`, `cookbook_`, `smart_`) and must extend
  three spots: the sidebar `List` sections in `RecipeNavigationSplitView`, `currentScope`,
  and `navigationTitle` in the view model. The **Smart Lists** section is already stubbed
  (commented-out `Section { Text("Coming Soon") }`).
- **Conventions to honor** (from `AGENTS.md`): `@Observable @MainActor` view models with
  `@State`/`@Bindable`; new type per file; user-facing strings in `Localizable.xcstrings`
  with manual symbol keys; modern `FormatStyle` for dates/numbers; add unit tests for logic
  (the `RecipeListQueryBuilderTests` pattern is the model for SQL-generation tests).

---

## Feature 1 — Meal Planner

Two distinct-but-related concepts, deliberately kept separate:

1. **Meal (a menu / saved recipe set)** — a reusable named collection of recipes ("Thanksgiving
   Dinner", "Weeknight Taco Night"). Template-like; not tied to a date.
2. **Planned meal (a scheduled instance)** — recipes assigned to a specific day and a meal-type
   slot (breakfast/lunch/dinner/dessert/…). May be built ad-hoc or instantiated from a saved Meal.

Keeping "Meal" (reusable template) and "Planned meal" (calendar instance) separate avoids the
classic trap where editing a scheduled dinner mutates the template you copied it from.

### Data model

```
@Table("meal")                         // reusable menu / recipe set
  id, name, notes, createdDate, lastModifiedDate

@Table("mealRecipe")                    // ordered membership
  id, mealId → meal(cascade), recipeId → recipe(cascade),
  sortOrder Int, servingsOverride Int?, note String?

@Table("plannedMeal")                   // one scheduled slot on one day
  id, date (day, store as start-of-day or a plain yyyy-MM-dd text),
  mealType Int (enum, see below), mealTypeLabel String?,   // label used only for .other
  sortOrder Int,                        // ordering within the same day+type
  sourceMealId String?,                 // provenance if instantiated from a saved meal (nullable, setNull)
  notes String?, createdDate, lastModifiedDate

@Table("plannedMealRecipe")             // recipes actually in that slot (ad-hoc, decoupled from meal)
  id, plannedMealId → plannedMeal(cascade), recipeId → recipe(cascade),
  sortOrder Int, servingsOverride Int?, note String?
```

- **MealType** — model exactly like `Difficulty`/`Rating`: an `Int`-backed
  `enum … CaseIterable, QueryBindable` with a fixed set (`breakfast, lunch, dinner, dessert,
  snack, other`) plus a `stringValue()`. Use `.other` + `mealTypeLabel` for user-specified
  types now; a full user-defined `mealType` table can come later if fixed set proves limiting.
- A planned meal owns its own recipes (`plannedMealRecipe`) rather than pointing at a `meal`,
  so scheduling from a saved meal is a *copy*. "Save this day's meal as a Meal" is the reverse
  copy. `sourceMealId` is provenance only.

### UI / integration

- **Sidebar**: new "Planner" section with a fixed **"Meal Plan"** item (opens the calendar
  view) and, optionally, saved **Meals** listed as items (`meal_<id>` scope showing that meal's
  recipes in the normal content list).
- **Calendar/week view** (new detail pane, strong candidate for a dedicated window on macOS
  like `RecipeDetailWindowView`): columns = days (week or month), each day grouped by meal-type
  slot. Reuse the existing drag-drop infra (`CategoryDropTargetView`/`TagDropTargetView` prove
  the pattern) to drag recipes from the main list onto a day/slot.
- **Recipe → schedule**: context-menu / detail-view action "Add to meal plan…" and "Add to
  meal…".
- Dates via modern `FormatStyle` (`.formatted(date:time:)`); a `WeekPlannerViewModel`
  (`@Observable @MainActor`) computes the visible date range and groups `plannedMeal`s.

### Feature parity ideas (vs. Paprika, Mela, Crouton, AnyList)

- **Generate a shopping list from a date range** — the highest-value integration. Collect all
  recipes across the selected planned meals, scale by `servingsOverride` via the existing
  `IngredientScaler`, aggregate ingredient lines (via `IngredientTextParser`), and write into
  the existing `ShoppingList` (freeform or structured `contentsForList`). This ties three
  existing subsystems together.
- Drag to reschedule / move a slot to another day.
- Per-day and per-slot notes; mark a slot "made" (could set `recipe.lastPrepared`).
- Recurring / repeat a meal across weeks.
- Print/export the week or month plan (reuse the HTML/print stack from Feature 2).
- Optional: EventKit calendar export (macOS/iOS) — later phase, needs a permission prompt.
- Leftovers / "cook once, eat twice" linking — later, niche.

### Phasing

1. Schema + `plannedMeal`/`plannedMealRecipe`; a read-only week view.
2. Drag-to-schedule, add/remove/reorder within a slot, notes.
3. Saved **Meals** (templates) + instantiate-into-a-day.
4. Shopping-list generation from a date range.
5. Print/export, recurrence, calendar export.

### Open questions

- Store `date` as start-of-day `Date` or `yyyy-MM-dd` text? (Text avoids timezone drift for a
  pure calendar day — recommended.)
- Month view in addition to week view for MVP, or week-only first?
- Should saved Meals appear in the sidebar, or only inside the planner UI?

---

## Feature 2 — Cookbook

**Rewritten 2026-11-06.** This replaces the first plan, which had chapter and recipe tables and called a
table of contents with page numbers "hard". Three things changed after that plan was written: the print
pipeline gained `RecipePdfComposer`, shopping lists gained per-row revisions with an item-level merge,
and the sidebar gained `SidebarSectionOrder`. The scope also grew to include text blurbs and photos
that are not in the library.

A cookbook is **one ordered list of items** that you use in two ways:

- **As a playlist.** Selecting `cookbook_<id>` in the sidebar shows its recipes in the normal content
  list, in cookbook order, with its headings as list section headers. The detail view and Chef View
  work as usual. This is all a cookbook needs to be useful, and a cookbook with no headings is simply
  a playlist.
- **As a book.** An editor, a live preview, and Print / Export as PDF / Export as HTML, with a title
  page, a table of contents with real page numbers, chapter openers, text pages and photos.

### Data model — one row, items as JSON

```
@Table("cookbook")
  id, title, subtitle String?, author String?,
  @Column(as: [CookbookItem].JSONRepresentation) items,
  @Column(as: CookbookOptions.JSONRepresentation) options,
  coverImageFilename String?,
  createdDate, lastModifiedDate
  // tier 3 (sync) adds revision + syncedSnapshot, exactly as SHARED-V0003 did for shoppingList

struct CookbookItem: Codable, Hashable, Identifiable {
  id: String                                  // UUIDv7, unique per item, NOT the recipe id
  kind: Kind
  enum Kind {
    case heading(text: String, level: HeadingLevel)        // .chapter | .section
    case recipe(recipeId: String, overrides: RecipeOverrides)
    case text(markdown: String)
    case image(filename: String, caption: String?, layout: ImageLayout)  // .fullPage | .inline
    case pageBreak
  }
}
struct RecipeOverrides { includeImage: Bool?, scalePercent: Int?, note: String? }  // nil = inherit
```

**Why JSON instead of the earlier relational plan:**

- **It matches how the app already models ordered content.** Ingredients and directions are flat lists
  with heading rows, and a cookbook is the same shape. Chapters are heading items, and the table of
  contents is derived from them. Moving a recipe to another chapter is one drag in one array, not a
  move between tables.
- **Mixed item kinds don't fit tables well.** Recipe, text, image and page-break items would need one
  table per kind or a sparse union table.
- **Sync is already solved for this shape.** Shopping lists sync as whole rows with a server-owned
  `revision`, a stored `syncedSnapshot` used as the merge base, and an item-by-item three-way merge
  (`ShoppingListMerge`). Cookbook items have stable ids, so that merge generalizes. The relational plan
  would have needed new reconciliation for a membership table (see the cross-cutting Referential
  integrity bullet).

**The cost:** there is no foreign key, so deleting a recipe doesn't remove it from cookbooks. A
`.recipe` item whose id doesn't resolve is a **missing recipe**:

- the playlist skips it;
- the editor shows a "Missing recipe" row with Remove;
- printing skips it and says how many were skipped.

Never auto-prune on read. A recipe that is missing only because it hasn't synced yet must come back
on its own.

**The same recipe can appear twice** (in two chapters, say). Item ids are unique, so the playlist's
list identity has to be the item id, not the recipe id.

**Migration:** tier 2. Create `cookbook` through the shared ledger as the next shared migration
(`SHARED-V0007` at the time of writing), with the id mirrored in KMP's `SHARED_MIGRATIONS`, even though
KMP shows no UI. Writes go through a `CookbookWriter` in `SaltyCore/Writes/`, which owns the sync
stamps (see the write rules).

**Images that are not in the library:** these are files owned by the cookbook, stored beside recipe
images under the library folder (for example `cookbookImages/<itemId>.jpg`), following
`RecipeImageManager`'s convention. They are the one genuinely new sync problem, because image sync
covers recipe images only. Until tier 3 adds them, another device shows a placeholder. An image item
could also point at an existing recipe's photo, which needs no new storage.

### Rendering and export

**HTML assembly (`CookbookToHtml`, SaltyCore).** The output is a title page, then a table of contents,
then the items in order:

- recipes as `RecipeToHtml` bodies, with overrides applied (`IngredientScaler` for `scalePercent`);
- text items through `MarkdownToHtml.bodyHTML`;
- images as `data:` URIs, as recipe photos already are.

**The assembled document must carry `MarkdownToHtml.contentSecurityPolicy`.** swift-markdown's
`HTMLFormatter` escapes nothing (see the Shopping Lists section), so the CSP is what makes user-written
text items safe. Its `img-src data:` already allows the images.

**Print and PDF go through `RecipePdfComposer`.** Each recipe is already paginated into its own PDF
before the PDFs are joined, so the page counts are known. That is what makes a table of contents with
page numbers straightforward:

1. Split the book into page-starting blocks: title page, table of contents, chapter openers, each
   recipe, and each run of text and image items between recipes.
2. Paginate every block except the table of contents.
3. Paginate the table of contents with placeholder numbers to learn how long it is, then fill in the
   real numbers. The page-number column has a fixed width, so the length doesn't change.
4. Compose everything.

Composer changes this needs:

- continuous page numbers across the book (today it prints "Page n of m" per recipe);
- the header shows the book or chapter title instead of the recipe name;
- no header or footer on the title page and chapter openers.

The WebKit print rules in `RecipeHtmlPrintTests` and the print-pagination notes still apply inside
each block.

**Screen preview:** a `WebView` of the assembled HTML, where the table of contents is anchor links with
no page numbers. "Preview PDF" builds the real file and shows it with `.quickLookPreview`, a SwiftUI
modifier on both platforms that needs no PDFKit view.

**Export:** PDF (the composed file), and HTML as a single self-contained file, since the images are
already data URIs.

**Options** (`CookbookOptions`, which composes `RecipePrintOptions` / `HTMLExportOptions` instead of
copying them):

- title page and table of contents on/off;
- table of contents depth (chapters only, or chapters and recipes);
- per-recipe content toggles inherited from `HTMLExportOptions`;
- headers and footers;
- paper size and theme (`RecipeHtmlTheme`).

### UI and integration

- **Sidebar:** a new `SidebarSection.cookbooks`, which gets reordering and hiding from
  `SidebarSectionOrder` for free. It has `cookbook_<id>` rows and a "New Cookbook" row. Extend
  `currentScope` and `navigationTitle` as the cross-cutting Sidebar bullet describes.
- **Adding recipes:**
  - an "Add to Cookbook ▸" item in the recipe context menu, for single or multiple selections, listing
    each cookbook plus New Cookbook…;
  - dragging recipes onto a sidebar row appends them (the `CategoryDropTargetView` pattern);
  - a recipe picker inside the editor.
- **Playlist scope:** the recipe list uses the cookbook's order and hides the Sort menu. Headings
  become list section headers. Search still filters within the cookbook.
- **Editor (`CookbookEditorViewModel`, `@Observable @MainActor`):**
  - the item list with `.onMove`, styled like the ingredient and direction editors (heading rows look
    like headings);
  - an Insert menu: Chapter, Section, Text, Image, Recipes…, Page Break;
  - title, subtitle, author and cover fields;
  - per-recipe overrides in an inspector or popover.

  On macOS the editor and preview sit side by side in their own window (the `RecipeDetailWindowView`
  precedent). On iOS, an Edit / Preview toggle.

### Phasing

1. Schema (shared ledger plus the KMP mirror id), `CookbookItem` and `CookbookWriter`, the sidebar
   section, Add to Cookbook, and the playlist scope with heading sections. Tests: item JSON round
   trip, missing-recipe resolution, the writer, and playlist ordering.
2. The editor: reorder, headings, text items, remove, and image items with local storage.
3. The book: HTML assembly with preview; PDF through the composer with continuous numbering, a title
   page and the paginated table of contents; Print and Export PDF/HTML. Re-run the print harness.
4. Polish: per-recipe overrides (image, scale, note), cover image, theme, header and footer choices.
5. Sync (tier 3): server table and endpoints with `revision` / `If-Match` as for shopping lists,
   `ShoppingListMerge` generalized into an item-list merge, and cookbook image upload. KMP UI is
   optional.
6. Later:
   - a portable cookbook export/import that carries the recipes, structure and images;
   - "Add all from a smart list" (once Smart Lists exist);
   - letting short recipes share a page;
   - a back-of-book index by recipe and main ingredient (`Ingredient.isMain`);
   - "Next recipe" in Chef View when it is opened from a cookbook.

### Open questions

- Name it **Cookbooks** or **Collections**? "Cookbook" sells the print feature, while "Collection"
  describes the playlist better.
- Does every recipe start on a new page (the book norm, and what the per-block pagination produces), or
  can recipes run together?
- Images inside Markdown text items: no for v1. The CSP allows only `data:` images, so images are their
  own items.
- Should a recipe item's playlist row show its override note?

---

## Feature 3 — Smart Lists + Advanced Search

A saved search/filter that resolves to a **dynamic** list of recipes (iTunes Smart Playlist
model): "everything with 'burger' in the title", "contains 'flour' as an ingredient", "tag =
vegan AND course = Main". The rule-builder UI doubles as an **Advanced Search** panel — same
engine, one transient, one saved. This is the most technically involved feature but has the
strongest existing foundation: `RecipeListQueryBuilder` already contains per-field SQL
fragments (name/introduction LIKE, ingredient/notes/variations JSON `json_each`, tag/category/
course `EXISTS` joins). The work is generalizing those into an operator-driven predicate
compiler.

### Data model

```
@Table("smartList")
  id, name, iconName String?, position Int,
  matchType Int,                              // 0 = all (AND), 1 = any (OR)
  @Column(as: [SmartListRule].JSONRepresentation) rules,
  sortOrderOverride String?, sortDirectionOverride String?,   // optional per-list sort
  createdDate, lastModifiedDate
```

Rules live as a Codable JSON array on the row (no separate table needed; they're always
read/written as a set). Define a portable rule model:

```
struct SmartListRule: Codable, Hashable, Identifiable {
  id: String
  field: SmartListField           // enum, see below
  op: SmartListOperator           // enum
  value: SmartListValue           // string / number / bool / date / relativeDays
}

enum SmartListField {             // maps 1:1 to a SQL clause builder
  name, introduction, source, sourceDetails,
  ingredientText, directionText, noteText, variationText,
  tag, category, course,
  rating, difficulty, servings,
  isFavorite, wantToMake, hasImage,
  createdDate, lastModifiedDate, lastPrepared,
  // later: nutrition.calories, nutrition.protein, …
}

enum SmartListOperator {
  contains, notContains, beginsWith, endsWith,      // text
  is, isNot,                                        // equality (enums, tag/category/course, bools)
  greaterThan, lessThan, between,                   // numeric / date
  inLastDays, notInLastDays,                        // relative date
  isSet, isNotSet                                   // null / empty
}
```

### Query generation — extend `RecipeListQueryBuilder`

This is the core. Today `searchCondition(pattern:options:)` OR's a fixed set of per-field
fragments. Refactor so each **field** exposes a `clause(op:value:) -> QueryFragment` and the
builder composes them:

- Reuse the existing fragments almost verbatim:
  - `ingredientText`/`noteText`/`variationText` → the existing `json_each` +
    `json_extract(value,'$.text')` subqueries (already handle the JSON-array shape).
  - `tag`/`category`/`course` → the existing `EXISTS (… JOIN …)` fragments (extend `is`/`isNot`
    to match by **id** as well as by name-LIKE).
  - `name`/`introduction`/`source` → `COLLATE NOCASE LIKE` with wildcard placement varying by
    operator (`%x%`, `x%`, `%x`).
  - `rating`/`difficulty` → integer compare against the enum `rawValue` (both are
    `QueryBindable`).
  - `isFavorite`/`wantToMake` → boolean `= \(bind:)`.
  - `hasImage` → `imageFilename IS [NOT] NULL`.
  - dates → SQLite `datetime()` math; `inLastDays(n)` → `createdDate >= datetime('now', '-n days')`.
- Combine rules with `AND`/`OR` per `matchType`, all through `\(bind:)` (never string
  interpolation of user values — keep the parameterized-binding discipline the builder already
  follows).
- Add a `RecipeListScope` case (e.g. `.smartList(rules:matchType:)`, or `.smartList(id)` with
  the VM resolving the row) so smart-list selection flows through the same `statement(...)`
  path and stays live-reactive via `@FetchAll`.
- **Unit tests**: extend `RecipeListQueryBuilderTests` — assert generated SQL per operator/
  field and per AND/OR, exactly as the existing tests snapshot `fragment(...).sql`.

### Advanced Search UI (shared with Smart Lists)

- A SwiftUI rule-builder (the spiritual successor to `NSPredicateEditor`): rows of
  `[field] [operator] [value]` with +/– buttons and an **All / Any** toggle. Value editor
  switches on field type (text field, tag/category/course picker, rating/difficulty stepper,
  date picker, relative-days field).
- **Advanced Search** = run the rules transiently (results in the normal content list) with a
  **"Save as Smart List…"** button that persists the exact same `[SmartListRule]` + matchType.
  One builder view, two entry points — maximal reuse.
- **Sidebar**: fill in the already-stubbed "Smart Lists" section; each `smart_<id>` selection
  sets the scope, loads rules, generates SQL. Add edit/delete/reorder.

### Nesting / grouping

Start with a single top-level `matchType` (all rules AND'd or OR'd). Support **one level of
nested groups** (e.g. `A AND (B OR C)`) as a fast-follow by making the rules model a small
tree (`SmartListGroup { matchType, children: [Rule | Group] }`) — the SQL compiler recurses
naturally. Ship flat first; the JSON shape should be forward-compatible with nesting.

### Feature parity ideas

- "Live" auto-updating counts in the sidebar.
- Live-updating (free via `@FetchAll` reactivity).
- Limit / "top N" and a sort override per list (schema has the columns).
- Duplicate a smart list; convert an Advanced Search to a smart list and back.
- Later: full-text search via SQLite **FTS5** for large libraries (the LIKE/json_each scans
  are fine for personal-scale libraries but an FTS index would scale text search) — a bigger,
  separate perf project.

### Phasing

1. `SmartListRule`/field/operator model + generalize `RecipeListQueryBuilder` into a
   clause-per-field compiler; unit tests.
2. Advanced Search panel (transient) driving the compiler.
3. `smartList` table + save/load + sidebar section (fill the stub) + `.smartList` scope.
4. Nested groups; per-list sort/limit; polish.
5. (Optional, later) FTS5 text index.

### Open questions

- Flat rules for v1 with nesting as a fast-follow — confirm that's acceptable UX.
- Which fields matter most for v1 (title/ingredient/tag/course/rating/favorite likely cover
  90%)? Trim the field enum accordingly to reduce surface area.
- Should a smart list optionally compose with the free-text search box, or fully own the scope?

---

## Feature 4 — Chef View — BUILT (v1, all three phases)

**As built, and where it differs from the plan below:**

- Files: `SaltyCore/ChefStep.swift` + `ChefViewDisplayStyle.swift`; `Salty/Views/ChefView/`
  (`ChefView`, `ChefViewHeaderBar`, `ChefViewIngredientsPane`, `ChefViewDirectionsList`,
  `ChefViewFocusStepView`, `ChefViewControlsBar`, `ChefViewTextSize`, `ChefViewWindowView`);
  `ChefViewModel` + `ChefViewSessionStore`; `ChefSessionState` + `ChefViewLaunch`;
  `ScreenSleepBlocker`, `ChefViewOpenAction`, `RecipeLastPreparedWriter`. Tests:
  `ChefStepTests`, `ChefViewModelTests`.
- **Menu command uses a focused scene value** (`ChefViewOpenAction`, mirroring
  `SearchFieldFocusAction`), *not* the NotificationCenter pattern the plan named: a notification
  fires in every open window at once, and this command has to mean "the recipe in front of me".
  ⇧⌘C, in the View menu next to Sort By.
- **No string catalog.** The plan called for manual symbol keys in `Localizable.xcstrings`; the
  app has no catalog and every user-facing string is a literal, so Chef View matches. Adding one
  is a separate, app-wide job.
- **Toolbar icon:** `rectangle.stack.badge.play`, from Rob's finalists. One-line swap in
  `RecipeDetailView` if `play` / `frying.pan` reads better in practice.
- **Step identity is the index into `recipe.directions`**, not `Direction.id` — imported ids
  aren't guaranteed unique within a recipe. Blank direction rows are dropped rather than rendered
  as an empty giant step.
- **"Next" completes the step it leaves; "Previous" un-completes the one it lands on** — so
  working through with the bottom bar alone leaves the check-offs right, and stepping back and
  forth doesn't mark the whole recipe done. Next never moves or swaps out: it stays in place and
  disables once the last step is checked off (`ChefViewModel.canAdvance`), because buttons
  shouldn't relocate under hands that have learned where they are.
- **"Made It!" is a quiet link, not a prominent button** ("Mark as Prepared Today", `.link` style
  on macOS as the detail view's "Scale…" does). Always available — you may not check off every
  step — but never competing with Next.
- **Text size is a discrete slider in a popover**, not the inline A−/A+ pair first built: one drag
  crosses the whole range (six taps to reach TV sizes was too many), `step: 1` keeps it on the
  fixed ladder of sizes, and the flanking A's stay tappable for single steps. The popover exists
  because an iPhone header bar has no room for a draggable slider inline.
- At compact width the bottom bar's chevrons drop their titles; everything in both bars is
  `fixedSize`, or a tight bar compresses button titles until they wrap one letter per line.
- Chef View is reachable from `RecipeDetailView` only, so the `webPreviews` alternate detail view
  (`RecipeDetailWebView`) has no entry point.
- `RecipeNavigationSplitViewModel.setLastMade` now delegates to the shared
  `RecipeLastPreparedWriter`, which "Made It!" also uses.

The original plan follows.

A full-screen, large-print view for actually cooking from a recipe: legible from across the
kitchen (and, via AirPlay mirroring, from a TV — this is the "Chef View + AirPlay first" step
of the Apple TV direction). **Pure presentation — no new tables, no migrations, no sync**, so
the cross-cutting migration/sync concerns above don't apply. Session state is in-memory only.

Naming: **Chef View** (decided 2026-08, over "Cook Mode"/"Cook View"). Three reasons:
MacGourmet called this exact feature "Chef View" and Salty ships a MacGourmet importer, so
migrating users already know the name; "view" is truthful ("this recipe, shown differently")
where "mode" implies app-wide state; and it stays clear of the `Cook*` prefix the Cookbook
feature already owns (`ChefView` vs `CookbookView` — unambiguous in menus and code). For
context, competitors converge on the generic term: Mela "Cook Mode", Crouton "Step by Step
Mode", plus "Cook(ing) Mode" in Paprika/NYT/Samsung Food — another point for a distinctive name.

### Decisions taken (2026-08)

1. **Default display: continuous list with a current-step highlight.** All steps stay visible
   in one large-print list; the *current* step is full-contrast and slightly larger, completed
   steps dim, upcoming steps remain fully readable. Tap any step to make it current;
   auto-scroll keeps it comfortably placed. Rationale: strict one-step-at-a-time views get in
   the way more than they help ("what did step 4 say?"), but a current-step concept preserves
   most of the focus benefit.
2. **Focus mode (one giant step at a time) is a toggle *inside* Chef View**, not a
   Settings item: huge left/right tap zones + swipe for prev/next, "Step 3 of 9" progress.
   Best for TV mirroring and messy hands. Last-used mode persists via
   `@AppStorage("chefViewDisplayStyle")` (a `RawRepresentable` enum in SaltyCore, per the
   `RecipeHtmlTheme` pattern).
3. **Progress survives within the app session, not across relaunch.** Checked ingredients,
   completed steps, and current step live in an in-memory, app-level store keyed by recipe id
   — you can leave Chef View, glance at another recipe, and come back. No DB writes, no
   staleness/expiry questions. Persist-across-relaunch can be revisited if interrupted cooks
   prove common.
4. **Timers are v2**, not v1 (see below).
5. **macOS presents as a dedicated window** (new `WindowGroup` scene, like
   `recipe-detail-window`), so the Chef View window can go full-screen on an external display/TV
   while the main app stays usable. iOS/iPadOS uses `fullScreenCover` (the
   `CreateRecipeFromWebView` precedent, `#if !os(macOS)`) — presented locally from
   `RecipeDetailView` rather than `RootPresentationsModifier`, because the detail view owns
   the live ingredient-scale state the cover needs, and local presentation makes Chef View
   available from every context that hosts a detail view (split-view column, macOS
   recipe-detail window) for free. `RootPresentationsModifier` stays reserved for
   root-launched sheets.

### Layout (adaptive, wide-screen first)

- **Regular width / landscape:** two panes — ingredients pinned left (~1/3, scrollable,
  checkable), directions right. This is the iPad-landscape / TV composition.
- **Compact width:** directions full-screen; ingredients one gesture away (bottom drawer or
  segmented flip — ingredients matter early, directions dominate mid-cook).
- Visual language matches `RecipeDetailView`: `.fontDesign(.rounded)`, high contrast, works
  in light/dark. Headings (`isHeading`) render as section headers in both panes; step numbers
  reuse the existing prefix-count-of-non-headings convention.

### v1 features

- **Entry points:** prominent "Chef View" toolbar button on the recipe detail view; macOS
  menu command + shortcut via the existing `NotificationCenter` pattern
  (`RecipeNavigationSplitViewModel` notification names + `Menus.swift`).
  **Icon:** the button always carries its text label (per AGENTS.md), so the icon is
  reinforcement, not the sole signal. Rob's preference: `play` (outline) or
  `rectangle.stack.badge.play` ("stack of steps, play" — a nice semantic fit); other
  candidates `frying.pan` (unambiguous cooking, best for icon-only contexts) and
  `play.fill`/`play.circle`. SF Symbols has **no chef's hat** — that would need a custom
  symbol asset (possible later refinement, and the best identity match for the name).
  Try the finalists rendered in the actual toolbar during phase 1 and pick visually.
- **Keep screen awake** while Chef View is open — new capability for the app.
  `UIApplication.shared.isIdleTimerDisabled` on iOS (set on appear, *always* cleared on
  disappear; the one justified UIKit touch), `ProcessInfo.beginActivity(.idleDisplaySleepDisabled)`
  on macOS.
- **Check-off** for ingredients *and* steps — large tap targets, `checkmark.circle.fill`
  convention from `ShoppingListDetailView`.
- **Text-size stepper (A / A)** in-view: overrides `\.dynamicTypeSize` on the Cook subtree
  (stepping into the accessibility sizes) rather than hard-coding point sizes — default
  Dynamic Type tops out below 10-foot legibility. Persisted as `chefViewTextSize`. This is
  the app's first deliberate text-size override; it stays inside the semantic-font system,
  which is the escape hatch AGENTS.md's "prefer Dynamic Type" rule intends.
- **Scaling passthrough:** entering Chef View with ingredient scaling active carries
  `ingredientScalePercent` in; quantities render via the existing
  `IngredientScaler.displayParts(for:scaleFactor:)` with the same footnote treatment. (The
  macOS window receives `recipeId` + scale percent as its Codable window value.)
- **"Made it!"** on completion (last step / finish screen) → existing
  `setLastMade(_:forRecipeIds:)`.

### Architecture

- `Salty/Views/ChefView/`: `ChefView` (adaptive shell), `ChefViewIngredientsPane`,
  `ChefViewDirectionsList` (continuous), `ChefViewFocusStepView`, `ChefViewControlsBar`.
- `ChefViewModel` (`@Observable @MainActor`, in ViewModels — follows the
  `RecipeDetailView` → `RecipeDetailViewModel` convention): current step, next/prev that
  skip `isHeading` rows, "Step X of Y" counting, check-off sets, display mode, completion.
  **Unit tests in SaltyTests** for step navigation/numbering around headings — this logic is
  exactly the kind that regresses silently.
- `ChefViewSessionStore` (`@Observable @MainActor`, app-level `@State` in `SaltyApp`,
  injected via `.environment`): `recipeId → session state` map implementing decision 3; also
  what lets the macOS window and a re-entered iOS cover share progress.
- User-facing strings as manual symbol keys in `Localizable.xcstrings`.

### v2 candidates (deliberately out of v1)

- **Tappable step timers** — detect durations in step text (regex precedents:
  `RecipeFromTextParser.swift`, `SchemaOrgRecipeJSONLDExporter.swift`), render as chips that
  start countdowns with local notifications. Own chunk of work: timer state, notification
  permission, multiple concurrent timers.
- **True external-display scene** — non-mirrored AirPlay where the TV shows Chef View while
  the phone shows something else. Plain mirroring works free in v1; this is also the bridge
  toward the phone-driven tvOS app direction.
- **Live Activity** (Lock Screen, Dynamic Island): planned — see dedicated section below. Home
  Screen widgets deferred.
- **Voice commands**: planned below.

### v2: Voice commands (planned 2026-11-06; phase 0 in progress)

Hands-free step control while cooking, on iOS/iPadOS 26+ and macOS 26+ only. iOS 18 and macOS 15 get
no voice button; there is no fallback to the older `SFSpeechRecognizer`.

**Engine.** `SpeechAnalyzer` with a `SpeechTranscriber` module:

- runs on-device, with no time limit and no server;
- downloads its model on first use through `AssetInventory`;
- takes the command vocabulary as `AnalysisContext.contextualStrings`, which biases recognition toward
  it.

The path is microphone (`AVAudioEngine` tap) → `AVAudioConverter` to
`SpeechAnalyzer.bestAvailableAudioFormat` → an `AsyncStream<AnalyzerInput>` → the analyzer. From its
results, a pure `ChefVoiceCommandParser` (SaltyCore, unit-tested) produces a `ChefVoiceCommand`, which
`ChefViewModel.perform(_:)` carries out through the same methods the buttons call.

**Commands.**

| Command | Phrases |
| --- | --- |
| next | next, next step |
| back | back, go back, previous, previous step |
| step *n* | step *n*, go to step *n* |
| stop listening | stop listening |

"Start over" is deliberately not a voice command, because it is destructive.

**Matching rule.** A command fires only when the whole utterance is a command phrase. The phrase may
carry the optional framing below, but no other words, so "next we add the garlic" does nothing.

- Optional prefix: "Salty, …", "Hey Salty, …", "OK Salty, …".
- Optional suffix: "… in Salty", "… please".
- Leading fillers ("um", "okay", "alright") are ignored.

These longer forms cost nothing to accept, and they are the fallback if bare words misfire in a noisy
or talkative kitchen. A "require 'Salty'" setting can follow if phase 0 shows false triggers.

The listener only runs inside Salty's Chef View, so other apps' voice features can't collide with it.
The one collision that matters is Salty's own future Siri phrase. "Hey Siri, next step in Salty" must
not advance twice: once through Siri and once through the in-app listener hearing the same words.
Siri normally interrupts the app's audio session, and phase 0 checks that it does.

**Lifetime.**

- Listens only while Chef View is on screen and the toggle is on. The toggle is remembered per device
  (`@AppStorage`).
- Stops when the app goes to the background (iOS) or the window stops being active (macOS).
- Only one listener runs per process, so the Chef View started most recently wins.
- The system microphone indicator shows whenever it listens. Audio interruptions and route changes
  (AirPods connecting) restart the audio side.
- A TV showing Chef View follows the phone through `ChefViewSessionStore`, with no extra work.

**Accessibility.** Voice commands are a convenience feature, not an accessibility feature. They must
themselves be accessible, and they must not get in the way of the system's own Voice Control:

- Every Chef View control already has a text label, even where only the icon shows, so "Tap Next"
  works in system Voice Control with no change. Audit this; there is nothing to build.
- The mic toggle carries an on/off value. The listening state is shown with an icon and text, never
  color alone.
- "Listening" and "Heard: Next" are posted as accessibility announcements.
- The feature is named **Voice Commands**, never "Voice Control", the name of the system feature.

**Permissions.**

- `NSMicrophoneUsageDescription`.
- On the Mac, the sandbox's Audio Input resource access (`ENABLE_RESOURCE_ACCESS_AUDIO_INPUT`).
- `SpeechTranscriber` needs no speech-recognition authorization: the iPad test showed one prompt,
  for the microphone. `NSSpeechRecognitionUsageDescription` was removed in phase 1.

**Phase 0 results so far (iPad, 2026-11-06; first pass, close range).**

- **One permission prompt** (microphone only), so `SpeechTranscriber` doesn't appear to need speech
  recognition authorization. Confirm against the "authorization" line in a fresh log, then drop
  `NSSpeechRecognitionUsageDescription` in phase 1.
- **Early (volatile) results arrive as the words are spoken.** Final results came 0.4–1.1 s after
  the speech ended, so firing early is what makes it feel instant.
- **False triggers are rare in practice.** Siri interruptions recovered.
- **The log shows two problems.** Both come from acting on early results:
  - *Firing on an unfinished utterance.* "Next" fired on the first word, before "step" arrived. That
    was harmless here, but "next we add the garlic" would fire the same way, which defeats the
    whole-utterance rule.
  - *Repeats in one breath merge.* "Previous step, previous step" was one utterance to the
    recognizer, so it went back once, not twice.

  **Both fixed the same day,** in `ChefVoiceUtteranceTracker` (SaltyCore, unit-tested):
  - An early result acts only after it has stood unchanged for a pause, 350 ms by default and
    adjustable in the diagnostics panel. A final result acts at once.
  - The parser counts back-to-back repeats of Next or Back (capped at 5), and the tracker acts on
    each repeat as it is heard, once per utterance.
  - Not yet re-tested on the iPad.
- **Not yet tested:** distance, music, AirPods, the Mac.

**Phasing.**

0. **Real-device test:** the parser, the listener, a mic toggle, and a Debug-only diagnostics panel
   showing each result with its lag and the command it fired. Measure on an iPad or iPhone in the
   kitchen:
   - latency when firing on early (volatile) results vs. final ones;
   - false triggers during conversation, with the extractor fan and with running water;
   - whether music from the same device keeps playing;
   - AirPods;
   - Siri interrupting the listener;
   - the Mac.
1. Ship-quality version of the above. **Done 2026-11-06:**
   - Fire on early results after a 350 ms pause (decided).
   - Removed the speech-recognition permission string.
   - Declined microphone access gets its own state, with an Open Settings button (the app's page in
     Settings on iOS, the Microphone privacy pane on macOS).
   - The diagnostics panel wraps to two rows on narrow screens.

   **iPhone layout (simulator review, 2026-11-07):**
   - With the mic button, the header was wider than a 390 pt screen and pushed all of Chef View off
     both edges. Even before that it had no slack: the recipe name never showed on iPhone, and a
     375 pt phone would have overflowed.
   - At compact width the header now drops the display-style button (More ▸ Display has it) and the
     recipe name, and tightens its gaps. That leaves about 39 pt spare at 390 pt.
   - The status strip cut "Salty needs microphone access…" off after two lines. The line limit is
     gone, and at compact width Open Settings sits under the message.
   - Open Settings opened Settings at its top level, not Salty's page, on the iOS 27.1 simulator.
     Check it on a device.

   **Left:** remove the diagnostics panel and its toggle once the remaining device tests (distance,
   music, AirPods, Mac) are done.
2. **Read-aloud. Built 2026-11-06, not yet tried on a device.**
   - `ChefStepSpeaker` does the speaking. It runs in its own audio session on iOS and uses the
     Spoken Content voice and rate.
   - `ChefReadStepButton` sits beside the step progress.
   - `ChefViewModel.readAloudText` is the text it reads.
   - The listener drops results overlapping Salty's speech, plus 0.5 s after it.
   - Moving to another step stops a reading.
   - The speaker button works on iOS 18 and macOS 15 too; only the voice trigger needs OS 26.

   The original plan: speaks the current step via `AVSpeechSynthesizer`. It is triggered by voice, since
   it matters most when your eyes and hands are busy:
   - **Phrases:** "read step", "speak step", "read it", "repeat", "say that again", "what's the
     current step", "what step am I on". These are the same whole-utterance matching and optional
     "Salty" framing, as one new `ChefVoiceCommand` case.
   - **What it says:** "Step 3 of 9", then the step text. A section heading comes first when the step
     opens a section.
   - **Also a speaker button** next to the step (or in More), for anyone who'd rather tap than talk.
     The same speech then helps low-vision cooks without VoiceOver running.
   - **While it speaks, commands are ignored**, so the microphone can't act on the app's own voice.
     Interrupting it ("stop") needs echo cancellation (voice processing on the input node), which
     comes later. Until then the speaker button doubles as stop.
   - **Defers to VoiceOver:** when VoiceOver is running, post the text as an announcement instead of
     speaking over it.
3. Siri and App Shortcuts: "Next step in Salty" and similar intents, for "Hey Siri" from across the
   room, AirPods, Watch and the Action button. These are wordier and slower, so they complement the
   in-app listener rather than replace it. They must not double-fire with it (see above).
4. Timer commands, once Chef View timers exist.

### Phasing

1. Shell + presentation (iOS cover, macOS window, entry points), continuous layout with
   current-step highlight, keep-awake, session store.
2. Focus mode + in-view mode toggle; text-size stepper.
3. Check-off, scaling passthrough, "Made it!", polish (auto-scroll behavior, compact
   ingredients drawer).

---

## Chef Live Activity (Lock Screen, Dynamic Island) — phases 1–2 built, rest planned

Glanceable **Chef View progress** on iPhone while the app is in the background or another scene is
in front: current recipe, step *n* of *m*, and a short step snippet. Tap opens Chef View; Next /
Previous buttons step without opening the app. **No new tables, no migrations, no sync** — the
session stays in memory as Chef View's does, and the running activity carries just enough of it to
survive the app being killed (see *The activity is the snapshot*). **iOS only** for v1; macOS has no
Live Activities.

**Why Live Activity first, not widgets.** Cooking is ongoing work with a current state that changes
every few minutes — the shape Apple built Live Activities for (timers, playback, deliveries). A
widget would show a timeline, not "you are on step 4". Recipe browsing on the Home Screen stays a
**later, separate** widget effort if ever needed.

**Apple HomeView is not a v1 surface.** As of 2026-11-21 Apple documents HomeView showing **widgets**
from the paired iPhone (support article 127246; a third-party reading of the HIG says small family
only). Apple's ActivityKit page lists the Dynamic Island, CarPlay, the Mac menu bar and a paired
Apple Watch for Live Activities, not HomeView, and says nothing about buttons or taps there. Earlier
drafts of this plan assumed otherwise. If a HomeView turns out to show the activity, that is a
bonus — nothing here is designed around it, and no UI text promises it.

### Surfaces and behavior

| Surface | Role |
| --- | --- |
| Lock Screen / banner | Step progress while cooking; Next / Previous buttons |
| Dynamic Island | Compact: name + progress label. Expanded: step text + buttons |
| iPad Lock Screen | Lock Screen only (no Dynamic Island), per Apple's ActivityKit docs. Not on the Home Screen: lock the iPad to see it. Not yet seen on a device |
| Apple HomeView | Unconfirmed (above). If it shows up, verify what it does before calling it supported |

**Privacy.** The Lock Screen shows the activity on a locked phone, and a paired watch or Mac (or a
HomeView, if it ever applies) may show it to others in the room. Content is the recipe name and the
cooking step only — no want-to-make lists, sync status, or other library metadata.

### Product decisions (decided for planning)

1. **Start** when Chef View appears, showing the same step Chef View is showing. `currentStep`
   falls back to the first cookable step without writing `currentStepId`; the activity uses that
   same fallback. **End on disappear if the session is still pristine** — opening Chef View and
   backing out must not leave a Lock Screen banner. Ingredient check-offs count as non-pristine
   (`ChefSessionState.isPristine`), so they keep the activity even when `currentStepId` is still nil.
2. **Keep running after leaving Chef View** while `ChefSessionState` for that recipe is not pristine
   and still valid — matches "leave Chef View, glance elsewhere, come back" without losing the
   kitchen display.
3. **End** when: the user resets progress / Start Over; the recipe is **edited** (its
   `lastModifiedDate` changes, from this device or by sync) or **deleted**; the user disables the
   feature in Settings; or a relaunch finds an activity it can't trust (see *The activity is the
   snapshot*). "Edited" is watched by the coordinator, not only checked by
   `ChefViewModel.recipeDidChange()` — that check runs only when Chef View opens, so after leaving
   Chef View it would never fire and the activity would show old step text with buttons stepping
   through old positions.
4. **Finishing.** Completing the last step switches the activity to a done state. If Chef View for
   that recipe is on screen, it stays until Chef View dismisses, then ends immediately. If the last
   step was completed **from the Lock Screen** (no Chef View to dismiss), the coordinator ends it
   right away with the done content and `dismissalPolicy: .after(30 minutes)` — otherwise it would
   sit there until the system's 8-hour limit. **"Made it!" stays in the app** — it writes the
   library, which a Lock Screen tap shouldn't do unseen.
5. **One activity at a time** — the Chef View that appeared most recently wins. That is the same
   "one recipe" idea as `ChefExternalDisplayCoordinator`, but **not the same lifetime**: the TV
   coordinator clears on disappear, and this activity must not.
6. **MVP includes Next / Previous** on the activity. The buttons share step math with
   `ChefViewModel.goToNextStep()` / `goToPreviousStep()`, extracted so both can call it. Reuse that
   math later for Siri Shortcuts (Chef View voice plan §3) so "Hey Siri", voice, the in-app buttons
   and the Live Activity never diverge.

### Non-goals (v1)

- Home Screen / HomeView **widgets** (including `systemSmall` "kitchen glance" widgets).
- Step timers on the Live Activity (waits on Chef View timers v2).
- Persisting cooking progress **in the library or a file**. The only copy outside the in-memory
  store is the one inside the running activity, and it dies with the activity.
- macOS menu bar / Dock tile substitutes.

### Architecture

**Where the button code runs.** An intent that adopts `LiveActivityIntent` runs in **the app's
process**, not the widget extension's (Apple: *LiveActivityIntent* and *Adding interactivity to
widgets and Live Activities*). The system wakes a suspended Salty, or launches it in the background,
to run `perform()`. So a Lock Screen Next goes through the same `ChefViewSessionStore.shared` as the
in-app button, and Chef View and the mirrored TV pick it up through observation like any other
change. There is no second writer, so no file, revision counter, file coordination, or Darwin
notification. (Earlier drafts assumed the extension ran the intent and designed an app-group
snapshot around that; it isn't needed.)

Developers have reported `perform()` not firing on iOS 18 with `openAppWhenRun = false` (Apple
Developer Forums thread 760342). The deployment target is 18.6, so the first thing phase 2 tests is
a Lock Screen tap on an 18.x device with the app suspended **and** with it killed.

**New target:** `SaltyLiveActivity` — a WidgetKit extension that hosts only the Live Activity
(`ActivityConfiguration`, Lock Screen / Dynamic Island views). No widgets in v1. It renders only
from what ActivityKit delivers; it never reads the library or the session store. It needs nothing
from SaltyCore — which matters, since SaltyCore drags in SQLiteData, GRDB, SwiftSoup, swift-html
and Markdown. The app Info.plist sets `NSSupportsLiveActivities`. No push entitlement and no
`NSSupportsLiveActivitiesFrequentUpdates` until a real timer needs sub-minute updates.

**Intent types** (`ChefNextStepIntent`, `ChefPreviousStepIntent`) must compile into both targets:
the extension names them in `Button(intent:)`, the app runs them. Their `perform()` hands off to the
app-only coordinator. Keep that hand-off to one small seam (a handler the app installs at launch, or
`#if` on a target-specific compilation condition) so the extension never sees the coordinator.

**Attributes and content.** ActivityKit's content budget is about 4KB.

- **Attributes** (fixed for the activity's life): `recipeId`, `scaleFactor`,
  `recipeLastModifiedDate`, and `openLink` — the tap's deep link, built by the app so the extension
  needn't know the link format.
- **`ContentState`** — display: recipe name, "Step n of m" plus the bare step number (the compact
  Island shows "3/9"), section heading, clipped step text, steps done / total, whether Next /
  Previous are enabled, whether the recipe is finished. Session:
  `currentStepId`, `completedStepIds`, `checkedIngredientIds` (a few dozen small ints at most). No
  photo. Compact Island shows name + progress label only; the step body is for the Lock Screen and
  the expanded Island.

**The activity is the snapshot.** When the app is killed the in-memory store is gone, but the
activity isn't, and a later Next tap launches the app in the background to run the intent. The
coordinator rebuilds the session from the activity at launch, before handling any intent:

- For each running `Activity<ChefActivityAttributes>`: load the recipe. If it still exists, its
  `lastModifiedDate` matches the attribute, and the activity isn't stale, seed
  `ChefViewSessionStore` from the `ContentState` and keep the activity. Otherwise end it.
- If more than one survived (shouldn't happen), keep the newest and end the rest.

This is not the "ghost progress" the in-memory rule exists to prevent: the user can see this
progress on their Lock Screen, and the alternative — a tap that launches Salty only for Salty to end
the activity the user just pressed — is worse. When the activity goes, so does the copy.

**Shared step math.** One pure type (recipe steps + `ChefSessionState` in, next session + display
out) implements the current-step fallback, `goToNextStep`, `goToPreviousStep`, `canAdvance`, and
`isFinished`. `ChefViewModel`, the voice commands and the intents all call it. It lives in the app
target beside `ChefSessionState`; it only moves to SaltyCore if another client wants it. Unit tests
sit beside the existing `ChefViewModelTests`.

**Main app coordinator:** `ChefLiveActivityCoordinator` (`@MainActor`, `@Observable`), beside
`ChefViewSessionStore`. iOS only. It keeps the active recipe's clipped cookable steps in memory so
a tap while the app is alive doesn't touch the database.

- Chef View appear: start or update, unless the user or the system has Live Activities off
- Chef View disappear: end if that recipe's session is pristine; if finished, end immediately;
  otherwise leave it up
- Any session change for the activity's recipe (in-app buttons, voice, intents): `Activity.update`
  with fresh content. Driven from the store, so no caller has to remember to do it
- Switch recipes: end the previous activity, start the new one
- Recipe watch: observe the activity's recipe row (`id`, `lastModifiedDate`) through SQLiteData
  while an activity is running; an edit, a synced change or a delete ends it and resets the session
  (the same rule `recipeDidChange()` applies)
- Launch: rebuild from running activities as above
- `staleDate` 3 hours after each update. The system ends activities at 8 hours anyway, so 8 would
  do nothing. A long braise can legitimately sit on one step for 3 hours: the stale view says "Open
  Salty to continue", and its buttons still work through the launch path

**A tap when the library can't be read.** A cold background launch needs the recipe to work out the
next step. With the phone locked, file protection or an external library folder (security-scoped,
possibly a file provider) may refuse access. In that case the intent leaves the activity as it is
and logs it; the next foreground fixes it. Verify on device (Open questions).

**Deep link — tap:** `widgetURL` is `salty://recipe/<id>?chef=1&scale=…`, a separate
`SaltyURL.chefView(recipeId:scale:)` case so existing `.recipe` call sites didn't change. Without
`chef=1` it stays "show this recipe". `scale` is validated like everything else a link carries: a
finite number above 0 and at most 100 (`SaltyURL.maximumLinkScale`), or ignored. It arrives through
`MainView.open(_:)` like any link. On macOS that opens the Chef View window. On iOS Chef View is a
`fullScreenCover` driven by `RecipeDetailViewModel.isChefViewPresented`, so `MainView` selects the
recipe and leaves a `ChefViewRequest`; `ChefViewRequestHandler` on that recipe's detail view takes it
and presents. Chef View already up for that recipe: nothing to do. A different recipe: that detail
view closes its cover, and the request waits until no Chef View is visible. Never stack a second
cover.

**Settings:** Toggle, default **on** — "Show cooking on Lock Screen", subtitle mentioning the
Dynamic Island and that the Lock Screen is visible to anyone who can see the phone. No mention of
HomeView. Respect the system Live Activities switch. No string catalog yet; literals like Chef View.

**Truncation (decided):** clip on a word boundary, then an ellipsis. Compact Island: no step body.
Lock Screen and expanded Island: step text 400 characters, section heading 80. The step limit is a
content budget, not the visible cut: the Lock Screen shows up to 4 lines (shrinking slightly before
it truncates) and the expanded Island 3, and SwiftUI's own ellipsis marks the cut. (It was 140, which
left a wide iPad Lock Screen half empty; changed 2026-11-26.) iOS caps the presentation's height, so every line
counts: the section heading leads the step inline, greyed ("For the Dough · Mix the…"), and the
progress bar shares a row with Previous / Next. On an iPhone 17 that took a long step from 2 lines
to 3 on the Lock Screen; the expanded Island fits 2. The coordinator's in-memory step list
stores the clipped strings.

**Look (decided 2026-11-27, against the HIG's Live Activities page):** the glyph is a solid salt-shaker
silhouette traced from the app icon, not the app icon itself (the HIG: a logo mark without a
container, never the whole icon) and not a generic fork and knife. Everything is tinted the icon
background's blue (`SaltyBlue`, in the extension's asset catalog), including the key line. In the
expanded Island the icon and the step count sit beside the camera, pushed in against it: left at the
region edges they poked into the island's rounded corners and were clipped (the HIG asks for content
wrapped tightly around the camera and concentric margins). The expanded Island is capped at 160pt
high, which is why it fits 2 lines of step text and not 3. The Lock Screen uses the HIG's 14pt margin.
The minimal presentation (several Live Activities at once) shows the shaker inside a ring of steps
done, since the HIG prefers live information there over a static logo. The compact presentation
keeps the plain shaker, as its trailing side already shows "2/4".

### App Intents

| Intent | Behavior |
| --- | --- |
| `ChefNextStepIntent` | `LiveActivityIntent`; runs in the app. Carries `recipeId`; no-ops unless it matches the running activity. Applies the shared step math to the store; the coordinator updates the activity |
| `ChefPreviousStepIntent` | Same, previous |
| (later) `OpenChefViewIntent` | Shortcut phrase; same deep link as tap |

The button intents keep `openAppWhenRun` false — Next on the Lock Screen must not foreground Salty.

**Deduping.** Every path is one `@MainActor` mutation of the store, so a spoken "next" and a button
tap that land together apply one after the other, as two taps on the in-app button would. Siri
Shortcuts that arrive while the in-app listener is active are still ignored (Chef voice plan).

### Phasing

1. **Foundation — built 2026-11-21.** `ChefStepNavigator` (the shared step math; `ChefViewModel`
   now calls it); `ChefActivityAttributes` in `SaltyLiveActivityShared/` (compiled into both
   targets); `NSSupportsLiveActivities` on the app's iOS builds; `SaltyLiveActivity` target (iOS
   only, embedded with an `ios` platform filter, no entitlements — no App Group needed) with Lock
   Screen / Island layouts; `ChefLiveActivityCoordinator` start / update / end, recipe watch, done
   state, and the launch-time rebuild from the activity (pulled forward from phase 2: without it a
   killed app would leave an activity nothing updates); Settings toggle; tap → Chef View deep link.
   Not yet verified on a device.
2. **Controls — built 2026-11-22.** `ChefNextStepIntent` / `ChefPreviousStepIntent` in
   `SaltyLiveActivityShared/` (hidden from Shortcuts); the hand-off is a same-named
   `ChefStepIntentRunner` in each target (the extension's is a no-op), so no registration or `#if` on
   target. `ChefLiveActivityCoordinator.step` waits for the launch-time rebuild, then applies
   `ChefStepNavigator.moving` to the store. Buttons on the Lock Screen and the expanded Island.
   Verified 2026-11-22 on the iOS 27.2 simulator (iPhone 17): Next on the Lock Screen with Salty
   suspended moved the step without opening it; with Salty force-quit, the press launched it in the
   background, which restored progress from the activity and then moved the step; tapping the
   Island then opened Chef View on that step. **Still to try: an 18.x device** (the `perform()`
   reports above) and a locked phone with a passcode.
3. **Shortcuts alignment** — App Shortcuts phrases for next / previous / open Chef View, on the same
   step math (voice roadmap item 3).
4. **Later** — a small widget, which is the documented way onto HomeView; Handoff /
   `NSUserActivity` only if asked for. Timers can then add `NSSupportsLiveActivitiesFrequentUpdates`
   and a countdown field on `ContentState`.

### Testing

- Unit tests: next / previous / fallback / finished, truncation, `ContentState` ↔ session
  round-trip, the launch rebuild (matching stamp keeps it; changed stamp, deleted recipe or a stale
  activity ends it), recipe-edit invalidation while Chef View is closed.
- Simulator ActivityKit previews for the layouts.
- Device, manual: leave Chef View, step from the Lock Screen with the app suspended, foreground,
  confirm Chef View and the mirrored external display show the step the button landed on. Repeat
  after force-quitting Salty. Repeat with the phone locked, and with the library in an external
  folder.
- StandBy as a glanceable-layout check.

### Open questions

- Does a locked phone let a background launch open the library? Default file protection should be
  fine after first unlock; an external library folder may not be. Decides how often the "tap can't
  read the library" fallback actually happens.
- Category and tag edits bump `lastModifiedDate` (`Recipe.touchLastModified`), so tagging a recipe
  mid-cook ends its activity and, as before, resets Chef View progress next time it opens. Only
  directions and ingredients actually invalidate positions; a narrower stamp would fix both.
- HomeView: does it show iPhone Live Activities, and do their buttons work there? Only matters if a
  device ever shows one.
- Privacy manifest wording if ActivityKit adds a required-reason API — check when the extension
  target exists; nothing in this design reads a new sensitive API on purpose.

### Relation to Chef View v2

- Listed under v2 candidates as **Live Activity**; widgets remain a separate follow-on.
- Voice §3 (Siri step intents) shares the step math and the store with the Live Activity buttons.
- Timers v2 can later push a countdown into `ContentState` when Chef View timers exist.

---

## Shopping Lists — BUILT (sync not yet enabled)

Unlike the three features above, this one exists. Recorded here because the sync decisions were
non-obvious and are otherwise invisible in the code.

### What shipped

Two list kinds, fixed at creation, on the pre-existing `shoppingList` table:

- **Checklist** (`isFreeform = false`) — `contentsForList`, a JSON array of
  `ShoppingListListContents { id, isCompleted?, isImportant?, isHeading?, text }`. Reminders-style
  rows, inline editing, heading rows for grouping by store/aisle.
- **Freeform** (`isFreeform = true`) — `contentsForFreeform`, a Markdown text blob, with an
  Edit/Preview toggle. Preview renders via Apple's `swift-markdown` (`HTMLFormatter`) into a
  themed HTML document shown in a `WebView` (`MarkdownToHtml`), so macOS and iOS are identical.

Sidebar has a single **All Lists** row; the list-of-lists is the content column and the selected
list is the detail column, mirroring the All Recipes → list → detail flow.

There is **no automatic conversion between kinds**, by design. A one-way *checklist → freeform*
action exists (`ShoppingListFreeformConverter.text(from:)`); freeform → checklist is deliberately
not offered, though `items(from:)` exists as its round-trip partner if that changes.

`MarkdownToHtml` carries a locked-down CSP (`default-src 'none'`). This is **required, not
belt-and-braces**: swift-markdown 0.8.0's `HTMLFormatter` does not escape *anything* — `visitText`
appends `text.string` verbatim, and `htmlEscaped()` doesn't exist in that release. Neither
sanitizing the parsed tree nor pre-escaping the source works (the parser decodes HTML entities, so
`&lt;b&gt;` becomes a live `<b>` again, and pre-escaping corrupts real Markdown). See the comments
in `MarkdownToHtml.swift`.

### Sync design — decided, not yet implemented

**Status: DONE across all three** — Swift client, SaltyKMP client, and Salty Server.

Decisions taken:

1. **No graveyard / tombstone table.** The watermark scheme in the Sync bullet above already
   guarantees "deleted, nothing else changed → stays deleted," which is the requirement. Accepted
   consequence: a remote edit arriving after your delete resurrects the list.
2. **Lists sync as whole rows. No item-level identity.** `contentsForList` stays a single JSON
   column; most-recently-modified list wins. **Known and accepted consequence:** two devices
   editing the same list concurrently means one side's changes are lost wholesale — tick "Milk"
   on the phone while the iPad adds "Bread", and whichever saves second overwrites the other.
   Promoting items to a `shoppingListItem` table with per-row timestamps is the fix *if* this
   ever proves painful in practice; it was judged not worth it up front.
3. **KMP adopts Swift's conflict behavior** (see next section).

**NULL backfill — DONE (`coalesceNullShoppingListColumns`).** This was the data-loss-critical
prerequisite. `lastModifiedDate` is `Date?`; rows predating `SHARED-V0002`, and anything KMP writes
until it mirrors that migration, are NULL. The reconciler maps a missing timestamp to
`Date.distantPast`, which is *always* `<= lastSyncDate` — so a NULL-stamped list would take the
`toDeleteLocally` branch and be **destroyed instead of uploaded** on its first sync.

The pass runs on every open, next to `coalesceNullRecipeColumns`, and repairs two separate hazards:

- **Decodability** — `name`, `isFreeform`, and `contentsForList` are non-optional on the Swift model
  but nullable in SQL (migration 0001, and KMP's `Schema.sq` likewise). A NULL in any of them fails
  to decode, which takes down the whole list-of-lists fetch, not just the offending row. Coalesced
  to `''` / `0` / `'[]'`.
- **Sync safety** — `lastModifiedDate` coalesces to `CURRENT_TIMESTAMP`. "Now" is deliberate: it
  biases toward *upload* (looks recently modified) rather than *delete*, i.e. the non-destructive
  direction.

`isFreeform` is **derived, not defaulted**: `contentsForFreeform` non-empty → `1`, else `0`.
Defaulting a NULL flag to `0` would open a row that carries freeform text as an empty checklist,
hiding content the user wrote. Covered by `coalescingRepairsNullShoppingListColumns`,
`coalescingInfersFreeformFromExistingText`, and `coalescingLeavesGoodRowsAloneAndIsIdempotent`.

This pass repairs existing rows but does not *prevent* future NULL writes — it stays as the
cross-platform safety net until KMP mirrors `SHARED-V0002` and starts writing the column itself.

**What was built (SaltyKMP repo).**

- **Schema parity** — `lastModifiedDate` added to KMP's `shoppingList` in `Schema.sq` (last column, so
  the order matches what the Swift `SHARED-V0002` ALTER produces on older DBs), plus `SHARED-V0002`
  mirrored into `SHARED_MIGRATIONS` with the same guarded-ALTER shape. `ShoppingListListContents`
  gained `isHeading` to match Swift. `DatabaseMigrationTest` now pins the shared-migration id list
  against the Swift side, so the two can't silently drift.
- **Server** — `ShoppingLists` table (`shopping_list`), `ServerShoppingList` DTO,
  `ShoppingListRepository`, and `/api/shoppingLists` routes shaped exactly like the vocab endpoints:
  a GET returning the **complete** list plus `X-Total-Count`, and per-id GET/HEAD/POST/PUT/DELETE.
  The complete-list guarantee is load-bearing — deletions are detected by absence, so that endpoint
  must never paginate or accept `modifiedSince`.
- **CMP client** — `syncShoppingLists` in `SyncService`, routed through the existing generic
  `SyncReconciler` (no fifth clone), wired into `syncNow` **and both** force-resync paths, with
  `clearAll()` extended so a server-wins reset doesn't strand stale lists.

`contentsForList` is stored server-side as JSON text rather than normalized, matching how the recipe
list columns work — consistent with the whole-row LWW decision above.

- **Swift client** — `syncShoppingListsWithDeletions` in `SaltySyncService`, routed through
  `RecipeSyncReconciler` rather than cloning the ~100-line hand-rolled diff each vocab path carries.
  Wired into `syncNow()` (step 4b) and **both** force-resync paths. Note `forceFullResyncFromServer`
  previously wiped recipes/courses/categories/tags and images but *not* `shoppingList`, which would
  have made a server-wins reset silently asymmetric — it now clears and restores lists too.
  `ServerShoppingList` keeps its conversions in an extension so the memberwise init survives, which
  is what makes a sparse older-peer payload representable in tests.

**A nil `lastModifiedDate` on the wire decodes to "now", never `distantPast`.** Same reasoning as the
local backfill: `distantPast` is always `<=` the watermark, so the list would be deleted rather than
kept. Pinned by `ShoppingListSyncTests.missingTimestampDecodesToNowNotDistantPast`.

**The vocab paths are still duplicated.** `syncCoursesWithDeletions`/`syncCategories…`/`syncTags…` are ~100
lines of near-identical copy-paste each, and they reimplement the reconciliation rules inline
rather than calling `RecipeSyncReconciler` — so that logic lives in four places and only one is
unit-tested. `RecipeSyncReconciler` is already structurally entity-agnostic (it operates on
`Entry(id, lastModified)`); it is only *named* for recipes. Route shopping lists — and ideally the
vocab tables — through it instead.

**Minor, pre-existing:** `AutoSyncCoordinator` observes `.fullDatabase`, so every checklist
checkbox toggle already schedules a debounced 90s sync that does nothing for lists. Harmless, but
worth scoping if list write traffic grows.

**Update (2026-08): per-row revisions + three-way merge superseded whole-row LWW.** Decision 2
above no longer holds: shopping lists now sync on a server-owned per-row `revision`, with a stored
`syncedSnapshot` of the last server agreement as the merge base (`SHARED-V0003` appends both
columns; view models and edit paths are untouched — dirtiness is derived as row-vs-snapshot).
Concurrent edits three-way merge item-by-item (`ShoppingListMerge`, vectors mirrored 1:1 from KMP
in `ShoppingListMergeTests`); unmergeable freeform conflicts survive as "(conflicted copy …)"
lists; uploads carry `baseRevision` so a race 409s into a merge instead of clobbering; server-side
deletes send `If-Match` so an edit beats a delete. `syncShoppingListsWithDeletions` no longer
routes through `RecipeSyncReconciler` (recipes and the vocab tables still do). Full design:
salty_kmp/SHOPPING_LIST_REVISIONS_PLAN.md.

---

## Cross-app deletion parity (Swift ⇄ SaltyKMP) — RESOLVED

**Status (checked 2026-11-06): done in both apps.** This section once described a live mismatch. It
is kept as history because the reasoning is the point. The authoritative rules are now in the
`salty-contract` repo's SPEC.md (SYNC-013, SYNC-016, SYNC-021, SHARED-V0005/V0006), not here.

**The problem as it was.** The two apps used opposite conflict policies on the same shared database
file:

- SaltyKMP wrote `deletedRecipe` tombstones and filtered the server manifest with them, so in KMP **a
  delete always won**.
- The Swift app had no tombstones and inferred deletions from absence plus the watermark, so in Swift
  **an edit won**.

So the outcome of "deleted on one device, edited on another" depended on which app you had deleted
from. Worse, absence alone can't tell "I deleted this" from "I never downloaded this". With a library
folder shared between clients, a recipe deleted in Salty and then synced from another client before
Salty itself synced could come back. A restored backup could also read as mass deletion.

**What resolved it.** Both apps converged on tombstones plus "an edit beats a delete":

- **Swift writes tombstones too.** `RecipeTombstoneWriter` records them in the same transaction as the
  delete (`RecipeDeleter`). `ClassifierTombstoneWriter` covers courses, categories and tags.
- **Both apps push tombstones first, checked against the manifest (SYNC-013).** A tombstone whose
  server copy changed after this device's last sync is dropped, and the recipe downloads instead. A
  tombstone for a recipe that exists locally again (re-imported under the same id) is dropped too.
- **Absence never deletes from the server (SYNC-021).** For every collection that has tombstones,
  `toDeleteOnServer` is advisory: only a tombstone deletes. A row the client can't prove it deleted
  is downloaded.
- **Agreement stamps replace clock guesses (SHARED-V0005/V0006).** `syncedModifiedDate` records what
  each row was when this device and the server last agreed, so "here, not on the server" is decided
  without comparing clocks.
- **Empty-side guards and complete manifests (SYNC-016).** An empty side is never read as a mass
  deletion in either direction, and paged fetches check `X-Total-Count`.
- **Shopping lists left this scheme entirely.** They use per-row revisions, a three-way merge and
  `If-Match` deletes.

### Residual risks (accepted; all fail toward "comes back", not "disappears")

- **The tombstone itself is lost** (a reinstall that resets the library, or a restore from a backup
  taken before the delete). The recipe is downloaded again rather than destroyed, and deleting it
  again finishes the job.
- **Clock skew** between the device that edited and the server's watermark can tip an edit-vs-delete
  race either way. With SYNC-013 the usual wrong outcome is that the recipe survives.
- **Shopping lists have no tombstones.** Their absence branch (SYNC-010) remains, guarded by SYNC-016
  and the revision checks.

---

## Browser hand-off — URL scheme and share extension BUILT (v1)

Goal: send a recipe page from a browser into Web Import with one tap or click. Decided 2026-10-13
after weighing the options: a web-page "Open with" handler and Universal Links are out (only the
default browser handles http(s); Universal Links need a domain we own), and command-line arguments
don't reach a running app — so everything funnels through one `salty://` entry point.

### What shipped (2026-10-16)
- `SaltyURL` (`Salty/Helpers`) parses and builds the links; `SaltyURLTests` pin the grammar. The host
  is the verb: `salty://import?url=<page>` and `salty://recipe/<id>`. Imports accept http(s) only
  (https assumed when the scheme is missing, as the address bar does); a recipe link is only ever an
  id to look up.
- `MainView.onOpenURL` dispatches. Import → `RecipeNavigationSplitViewModel.webImportRequest`, which
  the root presentation modifier turns into the full-screen cover (iOS) or the
  `create-recipe-from-web-window` (macOS; now `WindowGroup(for: URL.self)`, one window per page).
  Recipe → `showRecipe(id:)` (All Recipes, filters cleared, selected, scrolled), with an alert when
  the id isn't in the library. Pre-26 systems get an alert for import links.
- `CreateRecipeFromWebViewModel.importPage` loads the page and runs the existing scan once the
  navigation finishes. Nothing is saved automatically: the scan fills the import exactly as the Scan
  button does, and the "no recipe data" alert still shows when there's nothing to find.
- `ImportRecipeFromWebIntent` (`Salty/Intents`): the Shortcuts action takes a URL, validates it through
  `SaltyURL.importLink(for:)`, and returns `OpenURLIntent` on the salty:// link, so there is exactly
  one code path. A one-action shortcut with "Show in Share Sheet" is the iOS share-sheet route.
- Docs: README "Sending a Recipe Page to Salty"; the Web Import start page has the bookmarklet.
- **Share extension `SaltyShareExtension`** (added 2026-10-16, one target for both platforms; the project file
  was edited by hand -- `D4A5E0…` object ids). Activation: one web URL. macOS: `NSWorkspace.open` on
  the `salty://import` link and done, so Safari's Share button and Chrome's/Firefox's File ▸ Share all
  land in Web Import. iOS: a share extension can't open its app, so the URL goes into `ImportInbox`
  (App Group `UserDefaults`, `SaltyShareImport/`) and the sheet says "Sent to Salty"; `MainView` takes pages
  out one at a time on `scenePhase == .active` and whenever the Web Import cover closes
  (`RecipeNavigationSplitViewModel.isWebImporterPresented`). `SaltyShareImport/` (also `SaltyURL`) is a
  synchronized folder in both targets. The App Group is iOS-only: `Salty/Salty-iOS.entitlements` via
  `CODE_SIGN_ENTITLEMENTS[sdk=iphone*]`, with the id from the `SALTY_APP_GROUP` build setting on both
  targets (`group.com.inuvro.salty-dev` / `group.com.inuvro.salty`) and surfaced to code through the
  `SaltyAppGroup` Info.plist key. **Version and build number live in one place: the project-level
  user-defined settings `SALTY_VERSION` / `SALTY_BUILD`** (Project ▸ Build Settings ▸ User-Defined, or
  the two `SALTY_*` lines in each project-level configuration of the pbxproj). The app and the extension
  set `MARKETING_VERSION = $(SALTY_VERSION)` and `CURRENT_PROJECT_VERSION = $(SALTY_BUILD)`. Note that
  a target's General tab *resolves* these and shows plain numbers, with nothing to say they are
  inherited -- bump at the project level, never by typing into a target's General tab (that writes a
  per-target literal and forks them again; the Build Settings tab is where the `$(…)` is visible). A
  "Check Version Settings" run-script phase on both targets fails the build with directions the moment a
  target's resolved `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` differs from `SALTY_VERSION`/`SALTY_BUILD`,
  so a slip in the General tab is caught at the next build rather than at upload. The point:
  an appex carries its app's version by convention; a mismatch isn't a rejection, App Store Connect
  only sends an ITMS-90473 warning email after the upload. The display name uses the same trick:
  project-level `SALTY_DISPLAY_NAME` ("Salty Dev" in Debug, `Salty` in Release) is what every
  `INFOPLIST_KEY_CFBundleDisplayName` line in the app and the extension points at, so the Info tab's
  habit of rewriting that key into both configurations can no longer turn the Release app into
  "Salty Dev" (it had, for the fourth time, right before this change).

### Known limits
- Web Import reloads the page in its own WebView: no shared cookies with the browser, so paywalled or
  signed-in pages show their login wall. Only reading the live page (a share extension's JS
  preprocessing, or a browser toolbar extension) avoids that.
- Debug and Release builds both register `salty://`; LaunchServices picks one. Use
  `open -b com.inuvro.salty-dev 'salty://…'` to target the dev build.
- The scan runs on `.finished`; pages that inject their JSON-LD late may need a manual Scan.
- iOS inbox pages open when the app *becomes* active. In iPad Split View next to Safari the app may
  already be active, so the page waits until the next foreground transition; a Darwin notification
  from the extension would close that gap.
- The responder-chain `UIApplication.open` trick that would let the iOS extension open the app is
  unsupported and may break or be rejected; deliberately not used.

### Recipe links -- Copy Private Link and Open Recipe (2026-10-17)
Earlier (2026-10-16) "Copy Link" was held back: a `salty://recipe/<id>` link only resolves in the
user's own library, so next to Share it would read as a sharing feature. Built once the name says so
and Shortcuts consumes it -- 1Password's "Copy Private Link" vs. "Share" is the model.
- **Copy Private Link** (`RecipeLinkPasteboard`): in the recipe context menu with Get Info (not with
  Share/Export), and Edit ▸ Copy Private Link after the pasteboard group (OmniFocus keeps "Copy as
  Link" there), enabled for exactly one selected, saved recipe via `RecipeSelectionCommands`. Writes
  the link as both URL and plain text. No keyboard shortcut yet.
- **Open Recipe** (`OpenRecipeIntent`, an `OpenIntent`) over **`RecipeEntity`** (`Salty/Intents/`):
  properties Name, Private Link, Favorite, Want to Make; the picker shows the thumbnail and the first
  line of the summary. `RecipeEntityQuery` (an `EntityStringQuery`) reads through `RecipeEntityLookup`:
  ids in the order asked, name search with `localizedStandardContains` (case- and
  diacritic-insensitive, unlike the list's `LIKE`), suggestions = favorites by name then most recently
  modified, 50 at most. `perform()` (in the app's process, after the system has brought it forward)
  leaves `.recipe(id:)` in `SaltyLinkInbox`; the frontmost `MainView` takes it and runs the same
  `open(_:)` as `onOpenURL`, so a pasted link and the action share one handler and one "isn't in this
  library" alert. Returning `OpenURLIntent` on the link does NOT work: Shortcuts fails the action with
  "The provided URL scheme `salty` is unsupported; launch is prohibited" (LNURLLaunchRequestErrorDomain
  1, iOS 27 simulator, 2026-10-17). `URLRepresentableIntent` would need no `perform()`, but it takes
  universal links only. Verified end to end in Shortcuts on the iOS simulator (picker lists library
  recipes with thumbnails; running it shows the recipe).
- **Import Recipe from Web had the same bug, fixed the same way.** `ImportRecipeFromWebIntent`
  returned `OpenURLIntent` on its `salty://import` link and failed with the same error. That is the
  route the README gives for a one-tap iOS share-sheet shortcut, so it was broken since it shipped.
  It now opens the app (`openAppWhenRun`, plus `supportedModes = .foreground` on OS 26, where
  `openAppWhenRun` is deprecated) and leaves the link in `SaltyLinkInbox`. Verified in Shortcuts on the
  iOS simulator: Web Import opened on the page and ran its scan. Not tried from Safari's share sheet
  itself, nor on the Mac.
- Not done: Spotlight (`IndexedEntity` + `CSSearchableIndex`; the `OpenIntent` is already the piece it
  needs), an `EntityPropertyQuery` for Shortcuts' "Find Recipes where…", App Shortcuts phrases.

### Considered and not planned
- Importing inside the share extension (Safari's JS preprocessing reads the live page's JSON-LD, so
  paywalled/signed-in pages import without a login wall). Judged overkill on 2026-10-17: the current
  reload-in-Web-Import behavior is fine. If it comes back, send the JSON-LD through the App Group inbox
  and let the app scan it with `SchemaOrgRecipeJSONLDImporter`, rather than putting SaltyCore (and its
  database rules) in the extension.
- Universal Links only if a public domain appears. Registering the same `salty://` grammar in the KMP
  and Uno clients (Android intent filter, Windows protocol registration) is set aside for now.

---

## Suggested build order

**Chef View is orthogonal** — no schema, no sync, no query-engine dependency — so it can ship
before, between, or in parallel with any of the three below. Among the schema-bearing features:

1. **Smart Lists / Advanced Search** first — it deepens the query engine that everything else
   benefits from, has the strongest existing foundation, and the sidebar slot is already stubbed.
2. **Cookbook** second — mostly presentation over the existing HTML/print stack; low schema risk.
3. **Meal Planner** third — the most new UI surface (calendar), and its best feature
   (shopping-list generation) reuses `IngredientScaler`/`ShoppingList` which are stable.
