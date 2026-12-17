# Changelog

The release workflow publishes the section headed `## <version> - <date>` as the notes of that version's GitHub Release.

## 0.32.0 - 2026-12-17

- `pick_keybinding` accepts Tab and Shift+Tab without a modifier, as it does Home, End, Page Up, and Page Down.

## 0.31.0 - 2026-12-14

- `PICK_DEPS_HIDE=1` hides a `pick_choices` row while one of its prerequisites is off or hidden this way; such a prerequisite counts as off for the row, and the row still shows in the list of changes.
- `PICK_DEPS_TREE=1` draws tree branches before a `pick_choices` row whose prerequisite is shown in the same group.
- The leave question no longer hides Stay or Leave when the prompt behind it hides its first or second row.

## 0.30.0 - 2026-12-10

Columns, Enter, and keys now follow teakit 0.19.0.

- A left column reads as a plain list until its panel is shown. The prompt starts on the outermost column with its panel hidden; Space shows or hides it, Right, `e`, and Enter show it and go in, and Esc hides it before leaving. `PICK_GROUP_DESCRIPTION[k]` shows beside a left tab while the panel is hidden.
- With `PICK_SUBMIT_TAB`, the submit entry is the only way to submit. Enter on other rows does what `e` does, and on the submit tab it runs the focused row, so Enter on Cancel cancels.
- `[` and `]`, `PICK_KEYS_PREV_TAB` and `PICK_KEYS_NEXT_TAB`, are removed; Left and Right switch tabs and buttons.

To update, drop `PICK_KEYS_TOGGLE` or `PICK_KEYS_EDIT` bindings to Enter and `PICK_KEYS_SUBMIT=()` that only kept Enter from submitting below a submit entry, and set descriptions on left tabs where the column should say what each holds.

## 0.29.0 - 2026-12-07

- `PICK_HIDDEN[i]=1` hides a `pick_choices` row, and `PICK_ON_CHANGE` may set it, so a row can show only while another row calls for it. A hidden row takes no focus and is left out of the key check and the list of changes; it keeps its value and stays a prerequisite.
- `PICK_GROUP_OPENS[k]=1` makes a tab or left tab without items an entry that opens a screen: Toggle, Edit, or Submit on it returns `4` with `PICK_TAB` set to its ID. The caller shows its screen, may add rows or groups, and calls the prompt again, which starts on that entry with the values it returned.

## 0.28.1 - 2026-12-05

- A value change in `pick_choices` settles the rows once after `PICK_ON_CHANGE` only when the hook changed what they settle from, so a change on a few hundred rows takes about half the time. Results are unchanged.

## 0.28.0 - 2026-12-05

- `PICK_DETAIL[i]` shows dim lines below a `pick_choices` row while it has the focus: each a label, then tab-separated marks placed under the parts of the shown value.
- `PICK_VALUE_ERROR[i]` draws the listed parts of a row's shown value in the error color.
- Geometric shapes and dingbats such as ✓ and ■ count as one cell, so rows that hold them no longer lose their ends.

## 0.27.0 - 2026-12-05

- Edit on a row that may hold another key opens its choices in a box right below the row, not below the list. Left and Right move between them and Enter takes the highlighted one; digits and Esc work as before. In a narrow panel the choices scroll to keep the current one in view.
- The README is cut to an overview; the header of `lib/bash-prompts.sh` is the reference.

## 0.26.1 - 2026-12-05

- The submit tab keeps its actions when `PICK_VALID` excludes some rows. In 0.26.0 it showed too few of them, or none.

## 0.26.0 - 2026-12-04

- `PICK_SUBMIT_ACTIONS` replaces the submit tab's Submit and Cancel with the caller's labels, in its order; `PICK_SUBMIT_CANCEL[k]=1` makes action `k` act as Cancel and the others act as Submit. Labels are read at every draw, so `PICK_ON_CHANGE` may change them.
- `PICK_SUBMIT_CHOSEN` holds the position of the action that ended the picker, or `-1` when a key or signal did.
- Favorites show in the column's own order rather than the order of `PICK_FAVORITES`; a caller may rely on which IDs it holds, not on their order.
- `f` leaves the focus in place, on the entry that followed the moved one, or on the one before when none followed.

## 0.25.0 - 2026-12-04

- `PICK_GROUP_FAVORITES[k]` heads the left column of a side container with a favorites subhead. `f`, set by `PICK_KEYS_FAVORITE` and bound only then, moves the focused left tab under it as `section - label`, or back to its place.
- `PICK_FAVORITES` holds the favorites' group IDs in order, as input and as output after every return, including Cancel.

## 0.24.1 - 2026-12-04

- A fixed value of a key row that the row could hold as its keys, such as `ctrl+b`, holds those keys instead of standing for the default. Edit then offers to add or remove a key on it, and the capture window's default button skips it.

## 0.24.0 - 2026-12-04

- `PICK_KEYBINDING_MAX[i]=2` lets a key row hold two keys, joined with ` | ` and shown as `⌃B, ⌥B`. Edit then offers to change the keys, add a key, or remove one of two.
- `pick_keybinding_format` shows keys joined with ` | ` separated by `, `.

## 0.23.2 - 2026-12-02

- A `[` or `]` step from the rows to a page beside a side column focuses that column.
- `pick_keybinding` accepts Home, End, Page Up, and Page Down without a modifier, as it does `f1`-`f20`.

## 0.23.1 - 2026-12-02

- `pick_leave` answers with keys of its own and ignores the caller's rows, values, columns, and key bindings, so Enter answers it after a prompt that binds Enter to Toggle.

## 0.23.0 - 2026-12-02

Keys now follow the same rules as teakit 0.12.0.

- Esc and the Cancel keys go out one level in a layout and cancel only at the top. With `PICK_BACK=1`, Cancel returns `3` as Back does, so a caller's later prompts go back on Esc and `q`.
- `pick_leave` asks whether to leave and lose what changed.
- PgUp and PgDn jump between groups by default, and move a page where there is no group to jump to.
- `PICK_KEYS_LEFT` and `PICK_KEYS_RIGHT`, Left/h and Right/l, switch tabs from the rows as from the tab bar, and go out of and into a left column. They no longer change values: Prev/next value is unbound by default.
- Enter on a tab bar goes in instead of submitting.
- Edit is `e` by default, so Space moves an edit row through its values and `e` runs its edit function. `e` also enters another key in `pick_keybinding`.
- `PICK_NUMBERS=1` numbers the rows; a digit moves to its row, and chooses it in `pick_select`.

To update, replace a Shift+Tab Back binding with `PICK_BACK=1`, and drop group-jump bindings to Left/Right or rebind them. A caller that relied on Space or Enter to edit a row sets `PICK_KEYS_EDIT` to that key.

## 0.22.0 - 2026-12-01

- `PICK_LINK` makes a row a link: Toggle and Edit open the page of the row it names and focus that row.

## 0.21.2 - 2026-12-01

- Up from the rows focuses the nearest tab bar above them before the search box, matching Down.

## 0.21.1 - 2026-12-01

- The in-place review shows a spinner while it runs.
- Submit is dimmed while its in-place review is not ready.

## 0.21.0 - 2026-12-01

- `PICK_COLUMN_ALIGN` centers or right-aligns cell and value columns and their headers.

## 0.20.0 - 2026-12-01

- Submit tabs with `PICK_CONFIRM_PROMPT` show the scrollable diff in place and submit directly. Pickers without a submit tab still open the separate confirmation. `PICK_REVIEW_START` and `PICK_REVIEW_FINISH` let a submit tab review changes in the background.

## 0.19.0 - 2026-12-01

- Value rows gain `PICK_LABEL_STYLE[i]=muted`, which paints the label dim like a note.
- `PICK_FOCUSABLE[i]=0` keeps a row visible while focus navigation skips it. Such a row cannot be edited directly. A page of only such rows behaves as empty.

## 0.18.0 - 2026-11-30

- Backspace goes out one level wherever Esc does in nested tabs and columns, and returns from the submit review to the rows. On the outermost tabs it does nothing, and search boxes and value fields keep it for deletion. `PICK_KEYS_LEAVE` holds its bindings; remove Backspace from it before assigning Backspace to another action.

## 0.17.1 - 2026-11-30

- Keep search boxes and surrounding frames aligned by measuring ellipses and block characters as one terminal cell.
- Reach a search box with the arrow keys from rows, tab bars, and left columns. Down in the box keeps the filter and resumes navigation below it.

## 0.17.0 - 2026-11-30

- Opt-in search boxes filter the root (`PICK_ROOT_SEARCH`) or a tab, left tab, or page (`PICK_GROUP_SEARCH`). `/` opens the nearest box, Enter or Down keeps the filter, and Esc clears it. Set `PICK_FILTER_TEXT` to add searchable text to a row or `PICK_KEYS_SEARCH` to change the binding.
- Nested boxes combine their queries and show match counts. Filtering prunes empty branches while keeping Submit and recoverable boxes reachable. Hidden rows keep their values and still take part in dependencies, key clash checks, review, and submission.

## 0.16.1 - 2026-11-29

- Large prompts open faster and respond more quickly to held arrow keys. Queued keys are applied in order before the next redraw.
- Redraws reuse text measurements and left-column layout, and group counts update when values or selections change.

## 0.16.0 - 2026-11-29

- Containers nest: `pick_group`'s fourth argument, or `PICK_GROUP_LAYOUT` beside `PICK_GROUP_ID`, gives any tab or left tab a `tabs` or `side` layout of its own. `PICK_TABS=1` and `PICK_LEFTTABS=1` still set the root. A path holds up to four containers, including the root.
  - In a tab bar, Left and Right switch tabs and Down goes in. In a column, Up and Down switch tabs and Right goes in. Toggle or Edit also goes in. Up from a bar, or from the first tab of a column, goes out. Esc steps out one level.
  - `[` `]` step through the root's entries, including tabs at any depth. A column below the root is one step and reopens at the tab it showed last.
  - The first tab frame is heavy and deeper ones are light. When room runs short, columns become bars from the inside out, then every tab frame becomes a bar.
  - `PICK_TAB` may name any group on the way to a page, and reports the active page.
  - A misspelled layout, a layout on a section of a column or among the rows of a page, or a fifth container is an input error.
  - `examples/containers.sh` (`./demo containers`) shows tabs inside a left column inside a tab.
- `PICK_SUBTABS` and the list form of `PICK_LEFTTABS` keep working where they did.
- Keys on large pages of tabs respond slightly faster.

Existing prompts look and behave as in 0.15.0.

## 0.15.0 - 2026-11-27

- `PICK_LEFTTABS` may list IDs of tabs and sub-tabs: their page holds a column of left tabs beside its rows, inside their frames, while other tabs keep their layout. `PICK_LEFTTABS=1` still shows left tabs in place of the tabs.
  - The column stands for its tabs in the bars, so `[` and `]` move past it, and it reopens at the tab it showed last.
  - Down from the sub-tabs enters the column; Esc, and Up from its first tab, leave it. Left or Esc leave the rows for it.
  - Without room it becomes a bar inside the frames, then below the bars.
  - `PICK_TAB` names and reports the active left tab.
  - `examples/embedded.sh` (`./demo embedded`) shows a column in a sub-tab.
- `PICK_GROUP_COLUMNS`, parallel to `PICK_GROUP_ID`, gives a group's pages column headers of their own instead of `PICK_COLUMNS`.
- While the submit item of left tabs has the focus, the column shows without the box and panel of the tab before it.
- Large pages of tabs draw much faster: a key on a page of a 440-row prompt takes about 0.1 s instead of 1 s.
- `./demo` lists input elements and layouts and containers under their own headers.

Other prompts look and behave as in 0.14.0.

## 0.14.0 - 2026-11-27

- `PICK_LEFTTABS=1` shows the child groups of each root group as tabs in a left column, with the rows of the active one in a panel beside it. `PICK_LEFTTABS_FRAME=1` frames both. The submit tab becomes the last item of the column. Left or Esc leave the rows for the column; Up and Down move through it and Right opens a tab. On a narrow or short terminal the column gives way to a bar of tabs. See `examples/lefttabs.sh`.
- Value rows gain `PICK_LABEL_STYLE`, which paints a label bold or in the warning or error color.
- `PICK_ON_CHANGE` runs after a row takes a value, and once before the first draw, and may set the choices and label styles of other rows, such as one key that sets the keys of several applications.
- Fixed: the right wall of a framed row clipped with the ASCII ellipsis stood one cell too far.

Existing prompts otherwise look and behave as in 0.13.0.

## 0.13.0 - 2026-11-27

- Every tabbed prompt draws the active tab as a folder tab opening onto a frame around its rows, with or without sub-tabs. Tabs use heavy lines and sub-tabs light ones. Short terminals still fall back to plain tab rows.
- Inside a tab, Esc steps out one level at a time: from the rows to the sub-tabs, if any, then to the tabs. On the tabs it does what it is bound to, Cancel by default.

Compatibility: existing tabbed prompts look different and Esc no longer cancels from inside a tab. Prompts without tabs are unchanged.

## 0.12.0 - 2026-11-27

- `PICK_SUBTABS` opts a root group into sub-tabs: its child groups become a second tab bar inside a folder-tab frame.
  - `PICK_TAB` may name a sub-tab and reports the active one.
  - Up reaches the sub-tabs before the tabs.
  - `[` `]` step through sub-tabs in turn.
- See `examples/subtabs.sh` (`./demo subtabs`).

Prompts without sub-tabs behave as in 0.11.2.

## 0.11.2 - 2026-11-26

Documentation and examples only; the library behaves as in 0.11.0. This release also carries 0.11.1, which was not released on its own.

- The examples bind no submit key and leave submission to the Submit tab, since no modifier+Enter shortcut submits reliably across terminals.
- The key reference keeps the Cmd+Enter and Option+Enter tokens without recommending them.

## 0.11.0 - 2026-11-26

- Left and Right rotate a value row through its values; the tabs move to `[` and `]`.
- Up from the first row puts the focus on the tabs, where the arrows change the tab. The active tab is underlined, and reversed while the tabs have the focus.
- Edit keys open the edit function and Toggle rotates. A row keeps every text it started from or was given, so rotating does not lose an entered key.
- `PICK_FORMAT` gets the row index.
- With `PICK_CONFIRM_PROMPT`, submission opens a screen that lists the changes and asks to submit or go back with the rows kept; `PICK_REVIEW` fills its notes or refuses.
- The submit tab holds only Submit and Cancel.
- Cmd+Enter and Option+Enter can be bound.
- Fixed: escape sequences are read whole in any locale; a digit could end one in a UTF-8 locale and the rest was read as keys.

Compatibility: `PICK_SUBMIT_PROMPT` and Next value on Backspace are removed, and the tab keys moved from the arrows to `[` `]`.

## 0.10.0 - 2026-11-26

- A root group named in `PICK_SUBMIT_TAB` becomes the last tab of a value prompt. It lists the rows that change in every tab and asks to submit or cancel, so a caller can give Enter to Toggle. A review function adds notes, and rows that its plan acts on without a new value.

## 0.9.1 - 2026-11-26

- Fixed: a row's key and its default were compared as written, so two spellings of one key could both be submitted. They are now compared as read.
- Fixed: `pick_keybinding` accepted a starting value it would refuse at entry, such as a bare letter; it now starts entry instead.
- Fixed: the terminal was not restored when the caller had `set -e`.
- Fixed: an edit row that started empty could not return to its starting text.
- Fixed: on a narrow terminal, a cell after an empty column was not shortened and pushed the value off the screen.

## 0.9.0 - 2026-11-26

- `pick_keybinding` reads one key combination, on its own or for a row of `pick_choices`. On macOS a small window receives what a terminal cannot, such as Globe and Command combinations and system hotkeys, through `osascript` without compiling or permissions. Elsewhere the key is typed as text.
- Rows can be edited by a function, shown through a formatter, and carry extra columns.
- A key that two rows share is marked at once and refused on submission, and a caller's check can refuse or warn about each entered key.
- Arrows and technical symbols count as one cell.

Compatibility: `./demo keybindings` is now `./demo keys`.

## 0.8.0 - 2026-11-25

- `PICK_TABS`, `PICK_TAB`, and the tab keys show one root group at a time on every entry point, with one submission covering all tabs.
- `pick_choices` gives each row one of its own values instead of a checkbox. A row follows its prerequisites: turning one off turns the row off, or moves it to `PICK_WHILE_OFF`, and the picked value returns with the prerequisite.
- `pick_screen` runs a flow of prompts on the alternate screen and brings the earlier text back however the flow ends.

## 0.7.0 - 2026-11-25

- Shift+Tab is a key token, so Back can be bound to it while Left and Right jump between groups.
- `PICK_NOTE` shows dim text, such as a status, after a label.
- Messages are drawn between the list and the key hint, wrapped to the terminal width. Refusals are red, and the notice about other unchecked rows is yellow.
- Checked rows differ only by `[x]`, and read-only rows are dim.

Compatibility: `PICK_FOCUS_COLOR`, `PICK_SELECTED_COLOR`, and `PICK_GROUP_COLOR` are removed in favor of fixed looks.

## 0.6.1 - 2026-11-18

- Faster checkbox refresh: dependency lists are parsed without a subshell per token.

## 0.6.0 - 2026-11-17

- `PICK_WRAP_NAVIGATION`, on by default, wraps Up and Down around the ends of the list. Set it to `0` to stop at the ends.

## 0.5.0 - 2026-11-15

- Groups nest to any depth through `pick_group` and `PICK_GROUP_PARENT`, up to `PICK_MAX_GROUP_DEPTH`; declarations may precede or follow their parents.
- `pick_separator [before-id [label]]` inserts a display-only row that the cursor skips.
- `PICK_KEYS_PREV_GROUP` and `PICK_KEYS_NEXT_GROUP`, unbound by default, jump between groups at `PICK_GROUP_JUMP_DEPTH`.
- `PICK_GROUP_TAIL` takes group IDs and moves them after their siblings, including at the root.
- Each release attaches a standalone `bash-prompts.sh` built from the modular library, with `LICENSE`.

Compatibility: `PICK_SUBGROUP` and `PICK_SUBSUBGROUP` are replaced by nested groups.

## 0.4.0 - 2026-11-13

- Nested groups: a group can split into named sub-groups and sub-sub-groups, each level adds a header and indents the items below it, and the visible group headers stay pinned while the list scrolls.
- `PICK_GROUP_TAIL` renders named groups after the other groups of their parent.

## 0.3.0 - 2026-11-13

- `pick_dependencies` selects with dependencies from an initial state.
- Read-only checkboxes show their reasons.
- Clearing direct choices keeps the prerequisites they still need.

## 0.2.0 - 2026-11-12

- Single selection (`pick_select`) and ordinary checkboxes (`pick_multiselect`), alongside dependency-aware `pick_run`.
- Stable IDs, initial selection, configurable keys and colors, and caller-supplied questions.
- Inline rendering, sticky group headers, compact key hints, small-terminal layout, and resize handling.
- Back results for multi-step flows composed by the caller; runnable examples through `./demo`.
- Selected-index and immediate-dependent query helpers.
- Fixed: terminal restoration with returning signal handlers, and decoding of Escape followers.

Compatibility: dependency deselection defaults to `cascade`; set `PICK_DEPENDENCY_MODE=lock` for prerequisite locking. Basic selection APIs return 0 submitted, 1 cancelled, 2 invalid or unavailable, and 3 for a bound Back action.
