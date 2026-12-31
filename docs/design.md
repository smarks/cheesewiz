# CheeseWiz design

CheeseWiz is a cheese notebook for iPhone, iPad and Mac: one page per cheese with photos, a region map, attributes, tags, recipes, and logs of what you tasted and made, synced across your own devices through iCloud.

It will cost $0.99 on the App Store and be free to anyone who downloads it from GitHub, which as designed means building it from this repository (see Open items). How much of it is built is in the plan's status table.

This document is the design. The order of work is in [plan.md](plan.md).

![Wireframe of the Mac cheese page, Contents, search and eight iPhone screens](wireframe.png)

The wireframe's source is [wireframe.html](wireframe.html). It prints as four landscape pages. Home, Contents with its search and the fields that wait for their pencil were drawn later, in [home-wireframe.png](home-wireframe.png) ([source](home-wireframe.html)), and take the place of what the first one shows of them.

## Decisions

Set by the owner, 2026-12-28:

- **The app opens on a cheese page with a search box**, not on a list, with a table of contents added. (Changed 2026-12-30: it opens on Home; see below.)
- **A cheese page is a kind of cheese, with a tasting log and a make log beneath it.**
- **Recipes are of two kinds**: dishes that use the cheese, and cheesemaking recipes.
- **The make log is a dated journal.** No reminders, no measured readings (pH, temperatures, weights).
- **iCloud syncs one person's own devices.** No sharing with other people, no public catalog.
- **About 40 starter cheeses ship with the app, with photos.**
- **Notebook only.** Nothing on a page is generated; the "Wiz" is a name, not a feature.
- **Look: a cheesemonger's notebook** (cream paper, rind yellows, serif headings), with the code built so the look can be changed easily.
- **$0.99 on the App Store, free from GitHub.** This repository is public.
- **A Tags field on the cheese page**, taking any existing or new tags for a cheese.

Set by the owner, 2026-12-30:

- **The app opens on Home**, a front page with the ratings, in place of the page last read. Home leads on to that page with Continue. An app that was only in the background stays where it was.

Design choices made while working the mockup up, open to change:

- **The table of contents is a Contents page, and the app is treated as a book.** Each cheese is a page; Contents lists them, and every recipe. Home is the front of the book. Navigation is Home, search, Contents, and turning pages.
- **Page order is A to Z by name.** Contents can regroup its listing, but the previous and next arrows always turn alphabetically, so "page 9 of 40" has one meaning. Names that begin with no letter come last, as they do in Contents, so a new cheese is the last page until it has a name.
- **The app has one window**, because it has one book, open at one page: no New Window on the Mac, no second window on iPad. Closing the Mac's window saves and quits the app, and its Dock icon opens it again.
- **One picker serves all five attributes**, and attribute values are records, not code. A sixth attribute later (rind, age) is a line of configuration, not a schema change.
- **Tags are typed, not picked, and are stored the way attribute values are.** A tag is an attribute value of kind `tag`, so tags get search, Contents grouping, list management and duplicate folding with no second mechanism.
- **A recipe can belong to several cheeses** (fondue takes Comté and Gruyère), **or to none**; Contents lists every recipe, so none drops out of view.
- **Share hands the system share sheet a PDF of the page.** That is how the mockup's "share menu has to include generate PDF" is met; Save to Files, Print and Mail then act on the PDF. Tastings and makes are left out of it unless switched on.
- **Starter photos come from Wikimedia Commons under a stated license rule** (see Starter cheeses).
- **Ratings are out of five stars**, on tastings and on a batch's verdict.
- **iPad is included.** It takes the Mac layout.
- **SwiftData with CloudKit's private database.** Private-only sync is the case SwiftData supports directly.
- **Minimum iOS 18, iPadOS 18, macOS 15**; bundle id `com.origamisoftware.cheesewiz`; an XcodeGen `project.yml`. The iOS minimum, the bundle id prefix and XcodeGen follow [Deleks](https://github.com/smarks/deleks).
- **MIT license**, following Deleks. It covers the code; the starter photos keep their own licenses.
- **Deleted cheeses and recipes go to a Deleted list and stay there until restored or deleted permanently.** A delete syncs to every device, so a slip on one would otherwise be gone everywhere. Nothing leaves Deleted on a timer: a timed purge would destroy a page while another device might still hold notes on it that it had not sent.
- **Duplicates are folded, and removals and restores are records.** Two devices apart can each create what should exist once, and can disagree about a deletion; see Seeding, folding and removal.

Constraints to keep in view:

- **The CloudKit schema is permanent once deployed to production.** Record types and fields can be added afterward but never removed or retyped. The data model has to be right before the first App Store build.
- **CloudKit rules shape every model.** Each property needs a default or must be optional; each relationship must be optional and have an inverse; no unique constraints; no relationship may refuse a deletion (the deny delete rule). Uniqueness (one "Cow" in the milk list, one copy of each starter cheese) is therefore the app's job: see iCloud sync.
- **A copy built without a paid developer membership is designed to run without iCloud.** The iCloud capability is understood to need a paid membership (not confirmed; see the last item in this list), so a fresh clone builds with sync off. See Free build from GitHub.
- **The map pins regions; it does not shade their borders.** MapKit's place search returns a point and a bounding area, not a border outline.
- **The name sits close to Kraft Heinz's Cheez Whiz trademark.** Not checked. The display name lives in one configuration value so a rename is one edit.
- **How far the Apple platform facts here have been checked.** Read in Apple's pages, listed under Sources with what each says: no unique constraints; optional relationships with inverses; the additive-only production schema; the sync choices SwiftData offers; seven-day profiles for an account with no paid membership; place search returning map items and a bounding region. Stated by Core Data's own check of a model for CloudKit, which the test suite runs: that every property needs a default or must be optional, and that no relationship may use the deny delete rule. Not confirmed: that an account with no paid membership cannot use the iCloud capability (Apple's capabilities table is where that is stated, and its marks could not be read by script); how long such a build keeps running on a Mac; how conflicts merge; and what signing out does. Phase 8 of the plan settles the last two on real devices.

## The idea

CheeseWiz is a book of cheeses. Each cheese is a page, and Home is the front. A fresh start opens on Home, whatever is in the book. The page last read is remembered on each device by the cheese's record id, and Continue on Home turns to it; if that cheese has since been folded into a keeper it turns to the keeper, and if it is in Deleted or gone, or no page was read yet, there is no Continue. From Home, and back to it, there are three ways to move:

1. **Search**, top right. Results are rows; picking one returns to the cheese page on that cheese.
2. **Contents**, the table of contents: every cheese, regroupable, with the stars of the ones rated and marks for the ones tasted and made.
3. **Turning pages**, with previous and next arrows, A to Z.

Everything a cheese owns hangs off its page: photos, the region map, attributes, tags, recipes, tastings, makes.

## Screens

Letters match the first wireframe, which was drawn before Home.

### Home

What the reader thinks of the cheeses, where Contents says where they are. It has no controls that arrange it. In order:

- **The name of the book**, how many cheeses it has and how many are rated, tasted and made, and **Continue**, with the name of the page last read.
- **Your ratings**: every rated cheese, the best first, in the order Contents has them under Rating. A row has the picture, the name, the stars, the number of tastings and the day of the latest, and turns to the page.
- **Latest tastings**: the five newest of the whole book. One opens the tastings of its cheese.
- **Not rated yet**: how many, the first three with five stars each to press, those tasted before the others, and a way to them all in Contents. A cheese here turns to its page.

**A star pressed on Home** adds a tasting dated today, and Add notes comes beside it, which opens that tasting with the cursor in its notes. Another star changes the same tasting; the same star takes the rating off and leaves the tasting. The next star adds another if that one was deleted meanwhile. A tasting of today that says nothing yet takes the stars, and none is added. The counts follow at once, and everything else stays where it is, so that nothing moves from under the finger: the cheese keeps its row, and joins Your ratings and Latest tastings when Home is opened anew, from another place, by its button, or by coming back to the app on another day. Back from the tastings is not that.

**With nothing rated**, the ratings say how one is made and offer six familiar cheeses with stars to press; the list is a bundled file, `FamiliarCheeses.json`. Cheeses the reader added come first, one that is not in the book is passed over, and the first pages fill the places left. Under them are the ways to all of them, in Contents and on the Atlas, and beside or below them a few words on how the notebook works. **An empty book** says so, and offers New cheese.

The width decides the arrangement. Three columns of at least 320 points: the ratings in two, the rest in the third. Two: the ratings in both, the rest side by side below. One, as on an iPhone and at the text sizes for accessibility: one part under the other. Home is wider than a page, up to the theme's `widePageWidth`.

In the bar: Contents, search, New cheese and, on iPhone and iPad, Settings.

### Home and Back

Every screen but Home begins its bar with the same two buttons: **Home**, a house, and **Back**, an arrow with the name of the screen it leads to. Back goes to the screen the reader was on before: Contents or the Atlas as it was arranged, the page a search was made from, the recipe a cheese was opened from with the screens under it. Turning pages with the arrows is no step on that way. Home forgets it. A page, recipe or batch deleted meanwhile is passed over. Both buttons save what is being typed; only a new value in a list of Settings waits for Add or Return.

- The name is cut short where the bar is narrow, and on an iPhone's cheese page Home, Back and Contents are symbols only, and Settings is on Home and in Contents. VoiceOver always reads the name.
- **What lies over a screen** has a Home button at its left, and what closes it is its Back: Done in a picker, Close in the photo viewer, Cancel in the search of an iPhone and when values are merged. The system's own panels, such as the camera, are as the system makes them.
- **The Mac's Settings window** stands beside the book and has no Home. Its pages have Back.
- **A saved text is words on the page until its pencil is pressed.** The pencil stands beside every one of them: names, descriptions, recipes, tasting notes, the journal, captions. It opens the field with the cursor behind the last letter, and is then a check mark that ends the typing. The field being typed in has an outline in the accent color, which goes when the typing ends. Leaving it in any other way ends the typing too, and every way saves. The first field of a new cheese, recipe, tasting or journal entry is open from the start. A field that searches, or that adds something, is always open.
- **Undo stands beside the pencil** while the text differs from what it was when the field was opened, and puts that back, saved. It is then Redo. Each field has one step, forgotten when the page is turned or the screen or panel closed.
- **On iPhone and iPad the bar has a check mark too, while the field's own is out of sight**, as it is beside a long text, and while a tag is typed, whose field has none. Until then it takes the place of Settings on an iPad's cheese page, and of search and New cheese on that of a narrow iPhone.

### A / D · Cheese page

- **Name**, free text, with its pencil. Beside it, a summary of the logs: average rating, number of tastings, number of makes.
- **Search box**, top right.
- **Three thumbnails** down the left, with plus (add from camera, Photos or Files), minus (remove the selected thumbnail) and Show all (opens Photos). Clicking a thumbnail shows it in the image area; double-clicking opens the viewer.
- **Default image** and **Region map**, side by side. Each has an expand control that makes it fill the whole media area, and collapses it again.
- **Map**: a pin for every region picked below, framed to show them all, each with the name of its region beside it. Pins too near each other to be told apart, or for their names to be read, are joined into one pin that shows how many regions it stands for; pressing it goes closer until they part, and Show all regions goes back. At the largest text sizes the names stand in a line under the map instead, and name the regions in sight. One map shows half the earth at the most: of regions spread wider than that it shows as many as fit, and names the others under it. Regions on one spot, whose pin never parts, are named there too. A map is made no taller than shows its regions from west to east, so a tall one can leave its page blank below it. Show in Maps opens Apple Maps there.
- **Description**, free text, shown whole; while it is edited, the field scrolls when long.
- **Attributes**: Category, Region, Rennet, Milk, Texture. Each is a label and a field of chosen values that opens the picker.
- **Tags**, beneath the attributes: a plus after the last one opens a field you type into (see Tags field).
- **Recipes**, **Tastings**, **Makes** and **Share** at the bottom. The first three carry their counts.
- In the toolbar: Home, Back, Contents, the page-turning arrows, New cheese, and the iCloud state.

On iPhone the same elements stack in one column, with these differences: the thumbnails become a strip under the image; the search box becomes a magnifier button that opens the search field; Share and New cheese sit in the top bar; the field for a tag opens on a line of its own; and the iCloud state moves to the foot of Contents. The arrows sit in a bottom bar with "page 9 of 40".

### B / E · Contents

A page that reads like a book's table of contents: group headings, cheese names, dotted leaders, and the stars of each cheese at the right edge, with its region under the name. At the text sizes for accessibility the stars go under the name too.

- **One bar stays in sight** while the list scrolls: the search field, Group by and Show as menus that say what is chosen, and List or Atlas. A wide window has it in one line with the title; on an iPhone the field has a line of its own under the title, and the menus show only what is chosen. At the text sizes for accessibility the field alone stays, and the rest scrolls with the list.
- **The search field** narrows the list where it stands, with the search a cheese page has: a cheese is listed when the search finds it and Show lets it through, under the same headings. Recipes are found by their names, and the pins of the Atlas narrow too. A cheese found by something its entry does not show says where. A line above the list counts ("13 of 40 cheeses match “france”") and has Clear search. The words are part of how Contents is arranged: they are still there after a visit to a page, and a tag pressed on a page opens Contents without them.
- **Nothing found** is said in place of the list, or of the map, until the search changes. If Show is what hides the cheeses found, it says how many there are and offers Show all cheeses.
- **Columns**: under each heading the entries fill as many columns of at least 340 points as the page has room for, down the first and then the next: three on a 13-inch iPad on its side, two upright, and one on an upright iPhone and at the text sizes for accessibility.
- **Group by**: A–Z, Rating, Category, Region, Milk, Texture, Rennet, Tag. A cheese with two categories is listed under both; a cheese with none is listed under "No category". The same holds for the other groupings. Headings are in name order, with the one for no value last, and a heading with no cheese to show is left out. Under A–Z the headings are the first letters of the names, compared as page order compares them, so Époisses is under E; names that begin with no letter, and cheeses not yet named, share one heading at the end.
- **Group by Rating** goes by the average the cheese's page shows. The headings are 5 stars, 4 to 4½, 3 to 3½, 2 to 2½, 1 to 1½, Tasted, not rated, and Not tasted. Under each the best comes first; of equals, the one tasted most recently, and then page order.
- **Show**: All, Tasted, Made, Not yet tried. Tasted is at least one tasting, Made at least one batch, and Not yet tried neither.
- **Marks**: a dot, where the stars would be, for tasted and not rated; a triangle for made; the page you came from is in bold.
- **List or Atlas**: Atlas puts the same cheeses on a world map as pins; a pin lists the cheeses from that region. Regions close together share one pin, with the number of regions on it: pressing it goes closer until they part, and Show all regions goes back. Beside the map, or under it where there is no room beside, the same regions stand as a list, each with the number of its cheeses; choosing one there does what pressing its pin does, and brings the pin into sight.
- **Recipes**, a section after the cheeses: every recipe, A to Z, with its kind and its cheeses. A recipe with no cheese is listed here and nowhere else.
- **Deleted** at the foot, with a count. It lists deleted cheeses and recipes, each with Restore and Delete permanently.

Choosing any entry, in the list or on the map, turns to that page.

### C · Search results

Rows: a thumbnail of the default picture, the name in bold, a bit of the description, and where the match was found ("matched: category", "matched: recipe Fondue").

- Search reads names, descriptions, attribute values, tags, recipe names and text, tasting notes and journal entries.
- Case and accents are ignored: "comte" finds Comté.
- A query is its words. Punctuation separates words, in the query and in what is read, and an apostrophe is dropped from both: `brie, meaux` finds Brie de Meaux, `saint-nectaire` finds Saint Nectaire, and `dambert` finds Fourme d’Ambert. The symbols of arithmetic and money separate words as punctuation does, so `salt+pepper` finds Salt + Pepper Jack; an emoji is read as it is. A cheese is found when each word appears, anywhere in a word, in one of the places search reads for it; the words need not be in one place.
- Where a mark joins the letter before it to make another letter, the letter alone is not found in it: `маи` does not find Майский, nor `か` find が. A mark that makes no letter of its own does not stop a match: a Thai or Devanagari consonant finds a word in which it carries a vowel sign, so `ช` finds ชีสไทย while the word is still being typed, and `❤` finds ❤️. Accents on Latin and Greek letters are ignored, as above.
- The places, in order: name, attributes and tags, description, recipes, logs. A cheese is ranked first by the best place in which any of the words was found, so `comte fondue` puts Comté, which has a fondue recipe, above a cheese whose description mentions both words. Then by the last place it needed to find them all. Then, among names, by how well the name fits the query as a whole: the query is the whole name; the name begins with it; a word in the name begins with it; it is inside a word. So `brie` lists Brie, Brie de Meaux, Azure Brie, Aubrieville. Then by page order.
- The row names each place a word was found in. Of several recipes that hold a word it names the first by name; of several tastings or journal entries, the newest; and a tasting before a journal entry.
- Only what a page shows is read: a recipe counts for the cheeses it is linked to while it is in the book, and a recipe with no cheese makes no row; an attribute value counts under the name its page shows, and one of a kind this version of the app does not know is not read. Nothing in Deleted is found. Of a tasting only the notes are read, and of a batch only its journal entries.
- On Mac and iPad the rows drop down from the box with the cheese page still underneath. On iPhone they take the screen while the search field is active.

### F · Attribute picker

One component for all five attributes.

- A search field narrows the list to the values whose names hold what was typed, compared as names are, with case and accents folded.
- Ticks select one or several values.
- When nothing matches exactly, an "Add" row appears and creates the value.
- **Region** differs in one respect: adding a region looks the place up (MapKit search-as-you-type) and stores its coordinates, so the map can pin it. A region typed without a match is kept as a name with no pin, and the map says which regions it could not place.
- Renaming, merging and deleting values happens in Settings → Lists. Deleting a value that cheeses use states how many before it goes.

### Tags field

A free-form field on the cheese page for labels of your own: "holiday board", "favorite", "gift idea".

- You type. The tags in the book's list of tags are suggested as you type, those whose names hold what was typed, whether or not any cheese has them; choosing a suggestion adds that tag.
- Return or a comma adds what was typed. If no tag of that name exists, it is created; there is no separate "new tag" step.
- "Holiday" and "holiday" are one tag: names are compared with case and accents folded, and the spelling already in the book is kept.
- A tag's name, like an attribute value's, is kept on one line, a line break in it becoming a space, and has to show at least one character: a name made only of spaces or of characters that print nothing is refused.
- Each tag on the page has a × that removes it from this cheese. The tag stays in the book's list of tags until it is deleted in Settings → Lists.
- Clicking a tag opens Contents grouped by tag, at that tag.
- Tags are renamed, merged and deleted in Settings → Lists, beside the attribute lists.
- No tags ship with the starter cheeses.

### G · Photos, and the viewer

- Thumbnails at least three across, more on wide windows.
- **Plus** adds from the camera, the Photos picker, or Files. Mac and iPad also accept drag and drop. On Mac "camera" means Continuity Camera (import from iPhone).
- **Minus** deletes the selected photos, after a confirmation that names how many.
- **Export** saves the selected photos to the Photos app or opens the share sheet.
- **Sort by** name (caption), date taken, or location (place name; photos with no location last).
- The default image wears a star; any photo can be made the default.
- Photos attached to tastings and journal entries appear here too.
- **Viewer**: a tap on iPhone, a double-click on Mac. Pinch, double-tap and scroll-wheel zoom; swipe or arrow keys move between photos; caption, date, place and (for starter photos) credit are shown, and the caption is editable.

### H / I · Recipes and a recipe

- **Recipes** looks like Photos, but each tile is a recipe name with its kind (dish or make). Filter: All, Dishes, Makes. Plus offers New recipe or Link an existing one. Sort by name, date or kind.
- **Recipe**: name, kind, default image, Cheeses (the picker pattern again), Ingredients (editable text), Steps (editable text). Share produces a PDF of the recipe.
- **Minus** on a cheese's Recipes screen asks whether to take the selected recipe off this cheese or delete it.
- A recipe whose last cheese is removed or deleted stays in the book, reached from the Recipes section of Contents.
- A make recipe that batches follow cannot be changed to a dish; the refusal says how many batches follow it. The count includes a batch on a page in Deleted, which would follow the recipe again if the page were restored.

### J · Tastings

A dated list for this cheese, newest first. Each entry: date, rating out of five, where bought, notes, optional photos. The page's summary rating is the mean of the rated tastings, shown to the half star; a mean midway between two half stars shows as the higher.

### K · Makes

A list of batches for this cheese. Each batch: made-on date, the recipe followed (a link to a make recipe, optional), milk source, a journal of dated notes with optional photos, and a verdict (rating and text, with the date it was opened). Aging is shown, not stored: the time from the made-on date to the opened date, or to today while the batch is unopened.

### Settings

A screen opened from the page's toolbar on iPhone and iPad, and the app's Settings window on the Mac.

- **Appearance**: theme, each shown by a small sample in its own colors and fonts. It applies at once in every window and is kept on this device.
- **iCloud**: state, and the size of the book on this device.
- **Lists**: the attribute vocabularies and the tags, each value with how many cheeses use it. Merging and deleting ask first, and say how many cheeses the answer touches.
- **Starter cheeses**: restore any that were deleted.
- **Photo credits**, with the credit for the region sizes below them.
- **Privacy policy**, the text of [PRIVACY.md](../PRIVACY.md), and **About**.

### Rules that hold on every screen

- No control is enabled unless pressing it does something. Minus is disabled with nothing selected; the previous arrow is disabled on page 1; each says why where it stands.
- Nothing appears and vanishes by itself. iCloud trouble, a failed import or a region that could not be placed is shown as a row that stays until dismissed or fixed.
- All displayed text lives in a String Catalog, not in view code. English only at first, US spelling.

### Deleting

**Pages go to Deleted.** Deleting a cheese or a recipe moves it to Deleted, a list reached from the foot of Contents. A deleted cheese takes its photos, tastings and batches with it; its recipes stay in the book. A page in Deleted is out of the book: it is not in Contents, in search, in the page count or in the turning of pages.

- **Restore** puts the page back as it was.
- **Delete permanently**, for one page or for everything in Deleted, is the only action that destroys a page. It destroys the page, everything on it, and any copy folded into it. It asks first, and says that it cannot be undone and, once the book syncs, that all of it will go from every device. Emptying Deleted destroys the pages its list showed when the user confirmed; a page that another device's deletion brings into Deleted in the meantime stays there. The `Removal` that put the page in Deleted stays, so a copy of the page that reaches the device later lands in Deleted and not in the book. A starter cheese deleted permanently can therefore show in Deleted again, when a device that seeds late brings its own copy: that copy is not destroyed unasked, because it may carry notes the user made on it.
- Nothing leaves Deleted on a timer.
- A cheese with copies folded into it is one entry in Deleted, as it was one page in the book.
- While a page is in Deleted nothing is added to it, ticked on it or deleted from it, and no new link is made to it or from it; the same holds for a copy folded behind its keeper. There is one exception: a photo that a later starter version adds to a starter cheese is added to that cheese in Deleted too, so that Restore brings the cheese back as that version ships it. The page's own text can still change, by an edit that arrives from another device, and Restore brings the page back with that edit.

**Single items are deleted outright.** A photo, a tasting, a batch or a journal entry of the user's own is deleted at once, after a confirmation that names what goes. If another device changed that item while the two were apart, the outcome is CloudKit's to decide; the case is on the phase 8 checklist.

**How a deletion is recorded.** Deleting a page does not change the page. It adds a `Removal`: a small record naming what was removed, with the date. Restoring adds another, whose action is restore. Removals are never edited and never destroyed, so two devices cannot conflict over one; each can only add its own. Rule 3 under Seeding, folding and removal says how they are read.

The same record carries three other removals: a starter photo deleted and a starter attribute unticked on a starter cheese, so that a second copy of the starter cheese cannot bring either back; and an attribute value or tag deleted in Settings → Lists, so that it stays deleted on a device that was away.

## Data model

Every property has a default or is optional, and every relationship is optional with an inverse, as CloudKit requires. Every model carries a record id and a created date, both fixed at creation; folding relies on them.

| Model | Holds | Relationships | When a record is destroyed |
|---|---|---|---|
| `Cheese` | name, about (the Description field), modified, default photo id, starter key, merged-into | attributes, photos, recipes, tastings, batches | its photos, tastings and batches go with it; attribute values and recipes are unlinked |
| `AttributeValue` | kind key (`category`, `region`, `rennet`, `milk`, `texture`, `tag`), name, latitude, longitude, span in meters, starter key, merged-into | cheeses | its cheeses are unlinked |
| `Photo` | caption, taken-on, latitude, longitude, place name, thumbnail, credit, license, license link, changes made, source URL, starter key | original; one owner among cheese, recipe, tasting, journal entry | its original goes with it |
| `PhotoOriginal` | full-size image data, in external storage | photo | nothing else |
| `Recipe` | name, kind (dish or make), ingredients, steps, modified, default photo id | cheeses, photos, batches | its photos go with it; cheeses and batches are unlinked |
| `Tasting` | date, rating, where bought, notes | cheese, photos | its photos go with it |
| `Batch` | made-on, milk source, verdict rating, verdict notes, opened-on | cheese, recipe, journal entries | its journal entries go with it |
| `JournalEntry` | date, text | batch, photos | its photos go with it |
| `Removal` | target (a starter key, a pair of starter keys, or a record id), action (remove or restore) | none | never destroyed |
| `StarterReceipt` | starter version | none | nothing else |

Notes on the model:

- **Attribute kinds are configuration; attribute values are records.** The kinds (the five attributes and `tag`), their order, their labels, which one geocodes and which are typed instead of picked are listed in one bundled file. A later version of the app may add a kind. A version that does not know a value's kind keeps the value and its ticks in the store, shows it on no page and does not search it.
- **A page is in Deleted when the latest `Removal` naming it says so**, not by a field on the page. See Deleting.
- **A removal's date is its created date.** A removal is never edited, so the two are one value. Its action is stored as text, so that a later version of the app can add one. An action that a version does not know is not read as a removal; rule 3 says what it does.
- **No folded name is stored.** Names are folded in memory wherever page order, duplicates and search compare them. Two versions of the app may fold a name differently, and a stored folded name would then be rewritten by each in turn, through sync, without end.
- **The default photo is held as that photo's record id**, not as a relationship, so that choosing one writes one record and two devices choosing at once end with one answer. An id that names no photo in the page's gallery reads as no default.
- **Modified is when the page's own text last changed**: a cheese's name or description, or a recipe's name, kind, ingredients or steps. Attributes, photos, tastings, batches and links between pages are not counted.
- **The date of a tasting, a batch or a journal entry is a day, not a moment.** It is the day the reader chose, or their own day when the entry was added, and it stays that day wherever the book is read: a batch made at nine in the evening in New York is not a day older in Paris. The field is a `Date` that holds noon GMT of the day, and it is read, compared and counted in GMT. Entries of one day are ordered by their created date. A photo's date is a moment.
- **Span is the side, in meters, of the square that holds a region.** The map frames that square around the region's pin, so a region wider than it is tall is not cropped. Each shipped span is the smallest such square that holds the region's boundary in OpenStreetMap, rounded up to a kilometer. Brie, La Mancha and Northern India have no boundary on the map to measure, and ship with estimated spans of 120, 330 and 1,560 km.
- **Full-size image data sits in its own model** so that grids and lists, which need only thumbnails, never load it.
- **An imported photo is stored as a new HEIC file** of at most 4,096 pixels on the longer side, to limit the iCloud storage the book takes. Its picture is decoded, reduced if it is larger, and written again. Nothing of the old file is copied, so nothing private in it can come along. The cap is one configuration value.
- **A stored original says only this about its photo**: orientation, date and time zone, camera and lens, exposure, color, artist and copyright, and what an HDR photo needs to be shown as one, which includes two numbers from the notes an iPhone adds for itself. Where the layer that brightens an HDR photo is itself in color, as some software writes it, ImageIO does not hand it over, and the photo is stored without HDR. The place and the caption are kept only in the `Photo` record. A date written into the caption fields without a time is stored as midnight of that day.
- **Photos come in as** JPEG, HEIC and HEIF, AVIF, PNG, TIFF, WebP or GIF (its first picture). A RAW file is refused with a message of its own, which asks for a JPEG of it; the Photos picker hands over a JPEG by itself. Other formats are refused because there is no telling whether such a file is all there. A file that was cut short is refused as damaged. Damage in the middle of a file whose end is whole is noticed only when the picture cannot be decoded at all, which is the rule with a HEIC. Otherwise the photo comes in with the damage showing.
- **A picture too large to decode safely is refused.** The limit is on the memory that reducing it is estimated to take, 500 MB, and is one configuration value. A JPEG, HEIC, TIFF or ordinary PNG is halved while it is read, as often as it takes to stay under the limit. A JPEG can be halved only three times, and a square one comes in up to about 3,190 megapixels; for the other three the number of pixels sets no limit. The last halving can leave a photo smaller than 4,096 pixels: a JPEG of 8,000 by 7,000 is stored at 3,999 by 3,499. An AVIF, WebP, GIF or interlaced PNG is first decoded whole. It always comes in up to about 15 megapixels, and larger depending on its shape and depth. A HEIC or AVIF of more than 20,000 pixels on a side is refused whatever it would take, because Apple's decoder can hang on a file that declares a false size.
- **A photo taken with the in-app camera** carries no location. The app never asks where the device is.

## iCloud sync

- SwiftData's automatic sync with the CloudKit private database, container `iCloud.com.origamisoftware.cheesewiz`. The data lives in the user's own iCloud; no server of ours sees it.
- **Never signed in to iCloud**: the app works on the device alone and says so.
- **Signing out, and switching accounts, are not yet designed.** Forum replies attributed to Apple engineers (read as search summaries only, so unconfirmed) report that the synced store's local copy is removed when the user signs out or turns iCloud off for the app, and returns on signing back in. Phase 8 of the plan establishes what happens on real devices, including to a book made before the first sign-in, and this section is rewritten then.
- **Conflicts**: two devices editing the same field while apart resolve to the later edit. Whether CloudKit merges by field or by whole record is to be confirmed on devices; either way a long text edited in two places at once loses one edit.
- **iCloud state** is built from the account's status and from the sync events of the Core Data container that sits under SwiftData. SwiftData does not offer those events itself. The probe in phase 1 of the plan checks that they can be observed, and phase 8 builds the state on them. If they cannot be had, the state reduces to the account's status.

### Seeding, folding and removal

CloudKit will not keep anything unique, and devices can be apart for months. Three rules are meant to bring the book to one state on every device, whatever order changes arrive in. Phase 1 of the plan tests them over two and three stores before any screen is built; a rule that cannot be made to hold is changed here first.

**1. Identity never rests on a name.** Every record's id and created date are set once. Starter content also carries a starter key, set at seeding and never changed: `cheese.comte` for a cheese, `milk.cow` for an attribute value, `photo.comte-1` for a photo. A starter attribute on a starter cheese is known by the two starter keys together, `cheese.comte/milk.cow`. Everything else is known by its record id. Names can be changed, so nothing is identified by one.

**2. Duplicates are folded, never deleted.** Two cheeses with one starter key are duplicates. So are two attribute values of one kind with one starter key. Two values of one kind that share a folded name are duplicates too, but only while both are standing, meaning neither removed nor already folded. The one created first is the keeper; ties go to the lower record id. Both facts are fixed and synced, so every device picks the same keeper. The other is marked merged-into the keeper and hidden, and stays in the store.

- On every pass, whatever the user added to a folded cheese is moved to its keeper: photos, tastings, batches, recipe links, attribute values and tags. A tasting logged on a folded copy by a device that had not yet heard of the fold is therefore still moved when it arrives.
- Starter content on a folded cheese is not moved. The keeper has its own.
- The default photo follows the photos. When the keeper's default is none or a starter photo, and a folded copy's default is a photo the user added, the keeper takes that photo as its default; of several such copies, the one created first supplies it. A default the user chose on the keeper from their own photos stands. Where the id reads as no default, nothing writes another in its place: the page shows what it shows with none.
- A folded attribute value or tag keeps its own ticks; nothing is moved to the keeper value. The keeper is shown with the ticks of every copy folded into it that is not itself removed, and unticking it on a cheese clears that cheese's tick on all of them. A new tick is made on the keeper, and goes with the keeper if the keeper is later deleted.
- A text or name the user changed on a folded copy (it differs from the starter's) is carried to the keeper when the keeper's is still the starter's. Of several such copies, the one created first supplies it. When the keeper's was changed too, the keeper's stands, and the other remains on the hidden record.
- Merging two values in Settings → Lists is the same fold made by hand, with the value the user keeps as the keeper. After a merge the kept value shows on every page where either of the two showed just before it, and on no other: where a record of a starter attribute unticked on a starter cheese would now hide the merged value on a page that showed one of the two, the merge answers that record with a restore; a tick set aside by a later version of the app stays as it is, and goes on hiding the merged value on that cheese. Where two records are each marked merged into the other, the one created first is the keeper. A merged-into mark counts only between two records that can be duplicates, copies of one starter cheese or values of one kind, and that the removals treat alike; any other mark is ignored. Renaming a value to a name that another standing value already has offers that merge; declining it cancels the rename.

**3. Removals are records, and the latest one decides.** A `Removal` names a starter key, a pair of starter keys, or a record id, and carries an action, remove or restore, and a date; a restore undoes the removals before it. For any target only the latest counts. A removal that arrives late from another device, dated before a restore, therefore changes nothing. Of two dated the same moment, the removal counts. A new decision is dated after the one it answers: now, or one second after that one where it is less than a second old or is dated later than now, as it is when another device's clock runs ahead. What is done on a device therefore takes effect on that device. While the latest is a removal:

- a cheese or recipe is in Deleted. A removal by starter key covers every copy of that cheese, including one that turns up later;
- an attribute value or tag is hidden everywhere (pickers, pages, Contents, search, Settings → Lists), together with its ticks. Deleting one removes its record, every copy the device knows to be folded into it, and any starter key among them, so a seeded copy that arrives later is hidden too. Nothing restores a deleted value; typing its name again makes a new one, ticked on no cheese;
- a starter photo is deleted from the store wherever a copy of it turns up;
- a starter attribute on a starter cheese is unticked. Ticking it again adds a restore. On each pass the keeper cheese is made to match the latest record: unticked on every copy of the value, or ticked on the value's keeper.

Seeding skips whatever is removed.

**An action this version does not know sets its target aside.** A later version of the app may write an action that is neither remove nor restore. While such a record is the latest for a target, a version that does not know the action hides the target everywhere, as if removed, and otherwise leaves it alone: a page is not listed in Deleted and cannot be deleted permanently, by itself or with everything in Deleted; the pass neither destroys a starter photo nor changes a tick on its account; and seeding skips it. A photo that is set aside cannot be deleted by itself, and an attribute set aside on a cheese shows as unticked, with nothing there to untick. Read as a removal it would let an earlier version destroy what the later one meant to keep. There is one exception: a photo that is set aside still goes with the tasting, journal entry or batch it is on when the user deletes that, and with the page it is on when the user deletes the page permanently. They asked for all of it to go, and a refusal on account of a photo they cannot see would explain nothing. Of two records dated the same moment, the one with the unknown action counts. A decision made on this device afterward, such as ticking the attribute again, is dated after it and outranks it. Settings → Starter cheeses does not restore a cheese that is set aside.

**A removal covers what it names and no more.** A value or tag of the same name that the deleting device had not heard of is a different record: it stands, with its ticks, whichever reaches a device first, the deleted value's record or its removal. If it was folded into the deleted value before the removal arrived, it stands again; its ticks were never moved. A seeded copy folded into a typed keeper, unknown to the device that deleted the keeper, stands again in the same way.

"Latest" is by each device's clock. A device whose clock is wrong can win or lose a disagreement it should not; that is accepted for one person's devices.

**Seeding.** A `StarterReceipt` in the store notes which starter version the book has received. A device seeds a version it finds no receipt for:

- With sync off, or with no iCloud account: at first launch, at once.
- With sync on: when the first import from iCloud finishes. Until then the app shows the empty book with a row saying it is checking iCloud. If the import event cannot be had, or nothing has arrived after a set wait (a configuration value), it seeds anyway; rule 2 covers the double.
- A later starter version adds only the keys new in that version. A book with receipts for none of several versions is seeded with all of them at once, and gets a receipt for each.
- A cheese is seeded whole: its text, each of its attribute values, and its photos, the first listed for it being its default picture. A cheese that comes in a later version than a value it is ticked with is ticked with the value the book already holds, as the book shows it; a new copy of the value is made only when the book holds none.
- A photo that a later version adds to a cheese the book already has goes to the copy of that cheese created first, the keeper once copies are folded. A cheese in Deleted is given it too. A cheese that is gone from the store is not, and neither is a copy that already holds that photo. A cheese that had no photo at all and names no default takes it as its default picture; one that names a default whose photo is not in the book, because it has not arrived or was deleted, keeps the one it names, because the two cannot be told apart.
- Seeding is all or nothing. The receipt is made last, and if anything fails on the way, every record that seeding made is taken out again. A starter photo whose file cannot be read is no such failure: it comes with its caption and credit and no picture, and stops nothing. A book is therefore never left with half the cheeses, and never with a receipt for cheeses it did not get.

**The pass** (fold, then apply rule 3) runs after seeding, at launch, on return to the foreground, and after each import where that event is available. Running it twice changes nothing.

**First launch and the empty book.** On a first launch there is no page last read. With sync off, or with no iCloud account, the book is seeded at once, and Home offers familiar cheeses to rate. With sync on and an account, the book starts empty, and Home says so; when the cheeses arrive Home shows them, and the app does not turn to a page on its own. An empty book's Contents shows New cheese and a row offering the starter cheeses, whenever any of them is missing from the book. Choosing it seeds each version the book has no receipt for, with its receipt, so that the seeding that follows the first import does not add them a second time, and then restores the rest. Settings → Starter cheeses lists the starter cheeses that are missing, A to Z, and restores them, one or all: it adds a restoring record for each that was deleted and seeds again any that are gone from the store, using the attribute values the book already holds. A starter photo or attribute removed from one of them earlier stays removed. Restoring a cheese first seeds every starter version up to the cheese's own that the book has no receipt for, each whole and with its receipt, as the row on the empty book does; seeded alone, the later version would bring in an earlier version's value that its cheese is ticked with, and the earlier version would then make that value again.

## Starter cheeses

Forty, each with attributes, a pinned region and a short description written for the app. All but two have at least one photo; none with a license that fits the rule below was found for Havarti or Queso fresco:

- **Fresh**: Mozzarella di Bufala Campana, Burrata, Ricotta, Feta, Halloumi, Paneer, Chèvre, Queso fresco
- **Bloomy rind**: Brie de Meaux, Camembert de Normandie, Brillat-Savarin, Humboldt Fog
- **Washed rind**: Époisses, Taleggio, Munster, Limburger, Reblochon
- **Blue**: Roquefort, Stilton, Gorgonzola, Cabrales
- **Pressed, uncooked**: Cheddar, Gouda, Edam, Manchego, Havarti, Monterey Jack, Tomme de Savoie, Morbier, Raclette
- **Pressed, cooked**: Comté, Gruyère, Emmental, Parmigiano Reggiano, Grana Padano, Pecorino Romano
- **Stretched curd and others**: Provolone, Oaxaca, Brunost, Mimolette

The pickers start with working vocabularies (milk: cow, goat, sheep, buffalo; rennet: animal, vegetable, microbial; and so on), all editable.

**Photos.** The rule for gathering them:

- Source: Wikimedia Commons.
- Licenses accepted: public domain, CC0, CC BY. Nothing marked non-commercial (the app is sold) and nothing marked no-derivatives (the app crops thumbnails).
- CC BY-SA is common on Commons, but what share-alike asks of an app that bundles the photo is a legal question this document does not settle. Left out unless the owner rules it in.
- One manifest file, [StarterPhotos.json](../CheeseWizCore/Sources/CheeseWizCore/Resources/StarterPhotos.json), lists every starter photo with its author, license, a link to the license, the source URL, and what was changed (resized, cropped); CC BY asks for each of those. It is this repository's credits. The in-app Photo credits screen is made from it.

## Theme

The look is one swappable value.

- A `Theme` holds named colors (paper, ink, rule, outline, accent, chip fill, chip ink), fonts (title, heading, body, strong body, caption), shapes (corner radii, dash, photo frame) and the spacing of a page (its width, margins and the gap between sections). The paper is one plain color: no theme has a paper texture in this version.
- Views read the theme from the SwiftUI environment and use only its names. No view names a color or a font directly; a test fails the build if one does.
- Two themes ship: **Notebook**, the default, and **Plain**, which uses system fonts and colors. Plain is there to prove the swap works and for anyone who prefers it.
- A new theme is one new file and one line registering it.
- A theme may use any font: it names the family, weight and text style, and where a device lacks the family the system font takes its place, which a test rules out for every theme that ships.
- The PDF output uses the same theme values.
- Both themes honor Dynamic Type, Dark Mode and Increase Contrast.

## Sharing and PDF

- **Share** on a cheese page opens the system share sheet with a PDF of the page: Save to Files, Print, Mail, AirDrop, Messages.
- PDF contents: name, default image, a map snapshot, description, attributes and tags on page one; then that cheese's recipes; then a contact sheet of its photos. Tastings and makes are personal notes and stay out unless switched on in the share options.
- A recipe and a batch each share as their own PDF.
- A shared file has the theme's paper color; a printed page is white, so that a printer does not cover the sheet with ink.
- Every photo has its credit printed right under it, on the same page, and its caption below that. The licenses of most starter photos require it, and the file goes to other people.
- A photo that cannot be read does not stop the document. Its frame stays empty, with a label that says so.
- The text of a PDF can be selected, copied and searched. In some scripts many everyday words look right on the page but do not copy or search as they were typed. This is a known limit, and what follows is what has been found so far, not a complete list. It happens in Bengali, Gujarati, Gurmukhi, Odia, Tamil, Telugu, Kannada, Malayalam, Sinhala, Khmer, Lao, Burmese and Tibetan. In Hindi, Marathi and Nepali, among the words are those with a short i, which is typed after its consonant and drawn before it (दिन, आणि), those with an r joined to the consonant after it (गर्म, सर्व), and some with a dot or a moon over आ or ऊ, or with the vowel sign ृ (आंच, कृती). The same goes, in any script, for letters and emoji that are typed as several characters and drawn as one, such as some Hindi conjuncts, Arabic with vowel marks, Persian with a zero-width non-joiner, and emoji of a family or of a person with a skin tone and an occupation. It goes too for a line that starts in Latin letters and ends in Arabic or Hebrew, which is read in another order, and for brackets and angled quotation marks in an Arabic or Hebrew line, which come back turned around.
- Mac adds File → Export as PDF and File → Print.

## Free build from GitHub

Anyone can clone this repository and build the app at no cost, with Xcode and XcodeGen (the Xcode project is generated, not tracked). For that to work:

- Signing team, Mac signing identity, bundle id prefix, display name, iCloud container and a sync switch live in `Config/Local.xcconfig`, which is not tracked. A tracked example file documents each value.
- A fresh clone builds with **sync off**: a local store, no iCloud entitlement. That is the configuration meant for an Apple ID with no paid membership. On iPhone such a build stops working when its provisioning profile expires, seven days after issue, and has to be rebuilt and reinstalled. How long it keeps running on a Mac is not confirmed.
- A builder with a paid developer membership sets their own container and turns sync on.
- The repository holds no secrets; the app has no server and no keys.
- CI runs on GitHub-hosted runners only.

## App Store

- $0.99, paid up front. No in-app purchases, no subscription, no ads, no accounts.
- Privacy label: no data collected. The app needs a privacy policy all the same, linked from the listing and from inside the app (Settings).
- Permission prompts: camera, and add to Photos.

## Testing

- **Unit**: search folding and ranking; page order; seeding, folding and removal run against two and three stores standing in for devices; a check that every model obeys the CloudKit rules above; PDF contents; the no-raw-colors theme check.
- **UI**, on the iPhone simulator and on Mac: make a cheese, pick attributes, type an existing tag and a new one, add a photo from a fixture, find the cheese by search and through Contents, add a recipe, a tasting and a batch, and reach the share sheet.
- **Sync** itself cannot be automated in CI: it needs two signed-in devices. It gets a written two-device checklist, run before each release. CI does compile the sync-on configuration, so both variants keep building.

## Sources

Apple pages read for the constraints above, 2026-12-28 and 29, with what each was read for:

- [Creating a Core Data model for CloudKit](https://developer.apple.com/documentation/coredata/creating-a-core-data-model-for-cloudkit): no unique constraints; every relationship optional, and with an inverse.
- [Syncing model data across a person's devices](https://developer.apple.com/documentation/swiftdata/syncing-model-data-across-a-persons-devices) (SwiftData): the same limits under SwiftData; a schema is additive only once promoted to production.
- [Deploying an iCloud container's schema](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema): record types and fields already in production cannot be deleted.
- [ModelConfiguration.CloudKitDatabase](https://developer.apple.com/documentation/swiftdata/modelconfiguration/cloudkitdatabase-swift.struct): the sync choices SwiftData offers, which are automatic, a named private database, or none.
- [Configuring iCloud services](https://developer.apple.com/documentation/xcode/configuring-icloud-services): adding the iCloud capability and a container.
- [MKLocalSearch.Response](https://developer.apple.com/documentation/mapkit/mklocalsearch/response): map items and a bounding region.
- [Apple's membership comparison](https://developer.apple.com/support/compare-memberships/): for an account with no paid membership, provisioning profiles expire seven days after issue.
- [Supported capabilities (iOS)](https://developer.apple.com/help/account/reference/supported-capabilities-ios): the table of which capabilities each kind of account may use. Its marks for iCloud could not be read by script, so the claim that a free account cannot use iCloud stays unconfirmed.

## Open items

- **What "download from GitHub" covers**: source to build, or also a ready-built Mac app attached to GitHub Releases. This document assumes source only.
- **The name**, against the Cheez Whiz trademark and against existing App Store listings. Neither checked.
- **CC BY-SA photos**: in or out.
