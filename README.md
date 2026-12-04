# bash-prompts

Grouped interactive selection in Bash:

- `pick_select`: one highlighted item, returned as an ID in `PICK_VALUE`.
- `pick_multiselect`: checked items, returned as flags in `PICK_STATE`.
- `pick_dependencies`: initialized checkboxes with live dependency selection.
- `pick_choices`: one value per row, returned in `PICK_RESULT`.
- `pick_keybinding`: one key combination, returned in `PICK_VALUE`.
- `pick_run`: dependency-aware checked items.

All use the same terminal UI. Requires Bash 3.2+ and system `tput`, `stty`,
`dd`, `mktemp`, `cat`, and `rm`; key capture on macOS also uses `mkfifo` and
`osascript`.

The prompt is drawn inline at the cursor, below earlier output, and erased
when it ends, leaving the cursor where it started; print the result or the
next prompt from there. Start a prompt on a fresh line.
Exercised on macOS; other platforms are not yet verified.

## Install

Use a pinned release asset; no build step is needed:

```bash
curl -fsSLO https://github.com/undervoke/bash-prompts/releases/download/v0.19.0/bash-prompts.sh
source ./bash-prompts.sh
```

From a checkout, source the development entry instead:

```bash
source ./lib/bash-prompts.sh
```

The entry loads the feature modules in `lib/bash-prompts/` in the calling
shell, so `demo` and `examples/` run directly from a checkout. Snippets
below source `./bash-prompts.sh`; in a checkout use `./lib/bash-prompts.sh`.

## Single select

```bash
source ./bash-prompts.sh
PICK_ID=(terminal editor browser)
PICK_LABEL=(Terminal Editor Browser)
PICK_GROUP=(Workspace Workspace Tools)
PICK_PROMPT='Which app should open?'
PICK_VALUE=editor

if pick_select; then
    printf 'Selected ID: %s\n' "$PICK_VALUE"
fi
```

Move with Up/Down or k/j and press Enter to submit the highlighted row.
`PICK_VALUE` supplies the initial focus and receives the submitted ID.
Use `unset PICK_VALUE` to start at the first focusable row. A supplied initial
ID must exist and be included. An unfocusable initial row gives focus to the
first focusable row on its page, if there is one. Cancel leaves `PICK_VALUE` unchanged.
Checkbox state and dependency inputs do not affect single selection.

`PICK_NUMBERS=1` numbers the rows of a page in display order, in
`pick_select`, `pick_multiselect`, and `pick_dependencies`. A digit moves to
its row, and in `pick_select` a complete number also chooses it. With ten
rows or more, a digit that can start a longer number waits for the next key.
A digit bound to an action keeps that action.

## Multi-select

```bash
source ./bash-prompts.sh
PICK_ID=(editor formatter notes)
PICK_LABEL=('Editor' 'Formatter' 'Notes, drafts')
PICK_GROUP=(Tools Tools Documents)
PICK_STATE=(1 0 0)

if pick_multiselect; then
    pick_selected_indices
    for i in "${PICK_SELECTED_INDICES[@]}"; do
        printf '%s\n' "${PICK_ID[i]}"
    done
else
    rc=$?
    printf 'Selection ended with status %s\n' "$rc" >&2
fi
```

Parallel, dense, zero-based arrays describe each row; `PICK_VALUE` is a scalar:

| Input | Contract |
|---|---|
| `PICK_ID` | Unique identity. An unset entry falls back to its label. |
| `PICK_LABEL` | Display text; labels may repeat when IDs differ. |
| `PICK_NOTE` | Optional text after the label, such as a status. Messages name a row by its label alone. |
| `PICK_GROUP` | Group ID when groups are declared; otherwise single-level group text. Empty or unset places an item at the root. |
| `PICK_GROUP_TAIL` | Group IDs rendered after their siblings, including at the root. |
| `PICK_VALID` | `0` excludes a row; `1` or unset includes it. |
| `PICK_DISABLED` | Optional reason a visible checkbox or value is read-only; its initial state is retained. Applies to multi/dependency selection and value rows. |
| `PICK_FOCUSABLE` | `0` keeps the row visible while focus navigation skips it; unset means `1`. The picker keeps its value in place. A page of only such rows behaves as empty. |
| `PICK_STATE` | Selected flags (`0`/`1`) for multi-selection, input and output. |
| `PICK_VALUE` | Initial and submitted ID for single selection. |
| `PICK_PROMPT` | One line shown above the list. Unset shows a generic title. |
| Layout inputs | See [Tabs](#tabs) and [Composing containers](#composing-containers). |

`pick_multiselect` keeps the incoming selected flags, excludes invalid rows,
and accepts an empty selection. Dependency arrays do not affect it.
Both `pick_select` and `pick_multiselect` return `0` on submission, `1` on
cancellation, `2` for invalid input, no selectable rows, or an unavailable
interactive terminal, or `3` when a Back key was pressed. Read results on `0`;
on `3`, `PICK_VALUE` or `PICK_STATE` holds the unsubmitted state at that moment.

Each named group gets a header; multi-selection headers show selected/total
counts across its included descendants. The whole prompt fits the terminal
height: on a short terminal the spacers, hint lines, message, and title give
way to keep at least one list row. Scrolled-off ancestor headers stay pinned;
when space is tight, the nearest ancestors take priority and the focused
item stays visible. The title shows the focused position while scrolling.
A terminal resize repaints the prompt on a cleared screen.

## Recursive groups and separators

`pick_group <id> [label [parent-id [layout]]]` declares a group. `PICK_GROUP[i]` assigns
an item to that group; an empty parent places a group at the root. Labels
default to IDs and may repeat. An explicitly empty label adds neither a
header nor indentation. Each named ancestor adds one level of indentation.
The optional layout is described in [Composing containers](#composing-containers).

```bash
source ./bash-prompts.sh
pick_group tools 'Tools'
pick_group code 'Code' tools
pick_group editors 'Editors' code
pick_group terminal 'Terminal' editors
pick_group documents 'Documents'

PICK_ID=(vim formatter notes)
PICK_LABEL=('Vim' 'Formatter' 'Notes')
PICK_GROUP=(terminal code documents)
PICK_GROUP_TAIL=(documents)
PICK_MAX_GROUP_DEPTH=8
PICK_GROUP_JUMP_DEPTH=1

pick_separator formatter 'Formatting'
pick_separator notes                 # A plain divider
pick_separator '' 'End of options'    # A trailing separator

if pick_multiselect; then
    pick_selected_indices
fi
```

Group IDs are unique and nonempty so parent references identify one node.
Declarations may precede or follow their parents. `PICK_MAX_GROUP_DEPTH` is a
positive integer, defaulting to `8`; it counts parent links, including groups
with empty labels. Unknown group references, cycles, and excess depth return
an input error before terminal setup. Groups with no included descendants
have no display rows.

Sibling groups and direct items follow their first appearance in the included
item list. `PICK_GROUP_TAIL` moves the named group IDs after their siblings,
retaining relative order within the ordinary and tail groups. With no group
declarations, existing `PICK_GROUP=(Tools Tools Documents)` input creates
single-level groups with matching IDs and labels; empty text collects items
into one unnamed group.

`PICK_GROUP_JUMP_DEPTH` sets the structural depth for group jumps and defaults
to `1`; root groups are depth 1. It must be a positive integer; other values
return an input error. `PICK_KEYS_PREV_GROUP` and `PICK_KEYS_NEXT_GROUP`,
PgUp and PgDn by default, focus the first included item of the previous or
next group at that depth. Jumps follow
display order, including tail ordering, and change only the focus, preserving
selection and dependency state. An item above the reference depth moves to the
nearest eligible group in that direction. Unnamed groups remain eligible
destinations. Without a group in that direction, as past either end or at a
reference depth deeper than the tree, the keys move the focus a page of rows,
stopping at the ends.

`pick_separator [before-id [label]]` inserts a display-only row before the
specified item and any headers newly entered for that item. An empty or
omitted ID appends it to the list; an empty or omitted label draws a line.
Separators have no indentation or group membership, are skipped by the cursor,
and contribute nothing to selection results, dependencies, or group counts.
They follow their anchor when groups reorder; an excluded anchor hides its
separators, and an unknown ID returns an input error. Multiple separators at
the same position retain declaration order. They scroll with the list.

The helpers append to parallel `PICK_GROUP_ID`, `PICK_GROUP_LABEL`,
`PICK_GROUP_PARENT`, `PICK_GROUP_LAYOUT` and `PICK_SEPARATOR_BEFORE`,
`PICK_SEPARATOR_LABEL` arrays.
These arrays can also be assigned directly. Clear the corresponding arrays
when replacing definitions between prompts; all are initialized empty when
the library is sourced.

## Tabs

`PICK_TABS=1` shows the root groups as tabs below the prompt, and the rows of
the active one below them. It applies to every prompt with rows; every included row
needs a group. One submission covers all tabs. Tabs follow the display order of the
root groups and each keeps its focus while the prompt is open. Nested groups
keep their headers inside a tab unless the tab is itself a container.

The active tab is drawn as a folder tab, a box in heavy lines open at the bottom
onto a frame around its rows, with two cells of space around each label:

```text
                   ┏━━━━━━━━┓
   System     Keys  ┃  Apps  ┃  Submit
┏━━━━━━━━━━━━━━━━━━━┛        ┗━━━━━━━━━━━┓
┃ Editors                                ┃
┃   > Notes        installed             ┃
┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛
```

See [Composing containers](#composing-containers) for navigation. The active
tab is bold, and reversed while the tabs have the focus.

On a narrow terminal the active tab and the [submit tab](#submit-tab-and-confirmation)
stay visible and `<` and `>` stand for the tabs left out. The frame takes three
rows and four columns. Outside a UTF-8 locale the frame is drawn with `+`,
`=`, and `|`, and that of a sub-tab with `-` for its lines; a terminal that
draws ambiguous-width characters wide misaligns them. A terminal too short for
the frame shows the tabs as a row without it, with the active tab underlined.
Without these styles the active tab is marked as `> Tab` while the tabs have
the focus, or bracketed as `[Tab]` and `[> Tab]` without the frame.

### Sub-tabs

`PICK_SUBTABS` lists root group IDs whose child groups become sub-tabs of that
tab, in a row of their own; other tabs stay as they are. Every included row of
such a tab needs a child group, and deeper inline groups keep their headers
inside a sub-tab. `PICK_GROUP_JUMP_DEPTH` still counts from the root, so sub-tabs
are depth 2.

```bash
pick_group keys 'Keys'
pick_group desktop 'Desktop' keys
pick_group terminal 'Terminal' keys
PICK_SUBTABS=(keys)
PICK_TAB=desktop
```

Sub-tabs are drawn the same way inside the frame of their tab, in light lines
and with one cell around each label, so the rows of a sub-tab sit inside two:

```text
           ┏━━━━━━━━┓
   System  ┃  Keys  ┃  Apps
┏━━━━━━━━━━┛        ┗━━━━━━━━━━━━━━━━━━━━━━━━┓
┃                  ╭─────────╮               ┃
┃   Shared actions │ Desktop │ Terminal      ┃
┃ ╭────────────────╯         ╰─────────────╮ ┃
┃ │ Windows                                │ ┃
┃ │   > Next window      Cmd+`             │ ┃
┃ ╰────────────────────────────────────────╯ ┃
┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛
```

### Left tabs

`PICK_LEFTTABS=1` shows tabs in a column left of their rows instead of
`PICK_TABS`: the child groups of each root group, under its label. The rows of
the active tab show in a panel beside the column, titled with its label, and
the active tab is a box open toward the panel. The [submit tab](#submit-tab-and-confirmation)
is the last item of the column, without a panel or a box. Toggle or Edit on it
submits. When a diff is enabled, it appears beside the item without a panel
frame. Right enters the diff, Up and Down scroll, and Left, Esc or Backspace
returns to the item. Blank lines separate the
sections. `PICK_LEFTTABS_FRAME=1` also frames the column and the panel, with
`PICK_PROMPT` on the top border.

```bash
PICK_PROMPT='Shared actions'
PICK_LEFTTABS=1
PICK_LEFTTABS_FRAME=1
pick_group windows 'Tabs & windows'
pick_group new-tab 'New tab' windows
pick_group commands 'Find & commands'
pick_group find 'Find' commands
pick_group find-apps 'Applications' find
pick_group submit 'Submit'
PICK_SUBMIT_TAB=submit
PICK_TAB=find
```

```text
╭─ Shared actions ────────────────────────────────────────────────╮
│                        ╭─ Find ───────────────────────────────╮ │
│   Tabs & windows       │              Default key  Keybinding │ │
│     New tab            │ > Unified                 default    │ │
│                        │                                      │ │
│   Find & commands      │ Applications                         │ │
│ ╭──────────────────────╯     VS Code  ⌘F           default    │ │
│ │   Find                     iTerm2   ⌘F           ⌥F         │ │
│ ╰──────────────────────╮     Chrome   ⌘F           default    │ │
│     Find next          │                                      │ │
│                        │                                      │ │
│   Submit               │                                      │ │
│                        ╰──────────────────────────────────────╯ │
╰─────────────────────────────────────────────────────────────────╯
```

Left goes back to the column rather than reversing a value. The active tab is
bold, and the focused item of the column reversed, or marked as `> Tab` without
these styles. A count of changed rows keeps the room of its largest value, so the
column keeps its width. The column takes up to a third of the width and scrolls
to keep the active tab in view; the panel takes two rows and four columns more
than its rows, and the outer frame as many. Below 40 columns inside the outer
frame, or on a terminal too short for the panel, the tabs and the submit item
share one row above the rows.

In `examples/lefttabs.sh`, each key turns through `default`, `off`, and the
keys entered, as in [keys in value rows](#keys-in-value-rows), and Enter enters a
new one. `PICK_ON_CHANGE` sets every application that is not locked to the
unified value, and `PICK_LABEL_STYLE` paints Unified bold, an application that
differs from it and its Unified yellow, and the locked Chrome red.

#### Left tabs in a tab or sub-tab

`PICK_LEFTTABS` may instead list IDs of tabs and sub-tabs whose page is such a
column, beside tabs and sub-tabs that keep their usual layout: the child groups
of the page head the column, their child groups are its tabs, and deeper groups
keep their headers in the panel. The column and the panel stand inside the
frames of the tab and sub-tab, so `PICK_LEFTTABS_FRAME` does not apply, and the
submit tab stays among the root tabs.
`PICK_GROUP_COLUMNS` gives the rows of a page column headers of their own.

```bash
PICK_TABS=1
pick_group keys 'Keybindings'
pick_group macos 'macOS' keys
pick_group shared 'Shared actions' keys
PICK_GROUP_COLUMNS[${#PICK_GROUP_ID[@]} - 1]=$'\tDefault key\tKeybinding'
PICK_SUBTABS=(keys)
PICK_LEFTTABS=(shared)
PICK_COLUMNS=('Action' 'Default' 'Key')
```

```text
            ┏━━━━━━━━━━━━━━━┓
   General  ┃  Keybindings  ┃  Submit
┏━━━━━━━━━━━┛               ┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┓
┃         ╭────────────────╮                                              ┃
┃   macOS │ Shared actions │                                              ┃
┃ ╭───────╯                ╰────────────────────────────────────────────╮ ┃
┃ │                       ╭─ New tab ─────────────────────────────────╮ │ ┃
┃ │   Tabs & windows      │              Default key  Keybinding      │ │ ┃
┃ │ ╭─────────────────────╯ > Unified                 default         │ │ ┃
┃ │ │   New tab                                                       │ │ ┃
┃ │ ╰─────────────────────╮ Applications                              │ │ ┃
┃ │     Close tab         │     VS Code  ⌘T           default         │ │ ┃
┃ │                       │     iTerm2   ⌘T           default         │ │ ┃
┃ │   Find & commands     │     Chrome   ⌘T           default  locked │ │ ┃
┃ │     Find              │                                           │ │ ┃
┃ │     Command palette   │                                           │ │ ┃
┃ │                       ╰───────────────────────────────────────────╯ │ ┃
┃ ╰─────────────────────────────────────────────────────────────────────╯ ┃
┗━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━━┛
```

When navigation wraps, Down from the last left tab of an embedded column
returns to the outermost tabs.

### Composing containers

Set the root layout with `PICK_TABS=1` or `PICK_LEFTTABS=1`. Set a layout on
any tab or left-tab entry with `pick_group`'s fourth argument or
`PICK_GROUP_LAYOUT[i]` for `PICK_GROUP_ID[i]`:

| Layout | What it shows |
|---|---|
| Empty or `inline` | A page of rows and recursive group headers. |
| `tabs` | Its child groups as tabs. Each tab may have its own layout. |
| `side` | Its child groups as section headings, and their children as left tabs. Each left tab may have its own layout. |

For example, this path goes from root tabs through a side column to another
tab bar. Assign items to `files`, `display`, or their inline descendants:

```bash
PICK_TABS=1
pick_group profiles 'Profiles' '' side
pick_group desktop 'Desktop tools' profiles
pick_group editor 'Editor' desktop tabs
pick_group files 'Files' editor
pick_group display 'Display' editor
PICK_TAB=editor
```

The legacy lists still work in the positions described above. A nonempty
layout, including `inline`, takes precedence. Items go in inline pages; a side
section only names the entries beneath it. A misspelled layout, a layout on a side section or among
the rows of a page, or a fifth container on a path is an input error (status
`2`). The four-container limit includes the root: each frame costs at least
four columns and two or three extra rows, so deeper paths would usually
leave little room for rows and fall back to bars.

`PICK_TAB` can name a group on a container path; it opens at its first page
when no entry is remembered, and returns the active page's ID. An unknown ID
starts at the first page. Each container remembers its entry, and each page
keeps its cursor and scroll position while the prompt is open.

In a tab bar, Left/Right switches entries, Down/Toggle/Edit/Submit goes in
one level, and Up goes out. In a column, Up/Down moves across sections,
Right/Toggle/Edit/Submit goes in, and Up from the first entry, or Left in a
column inside another container, goes out. From the rows, Up at the first
item reaches an innermost tab bar. Left/Right switch to the entry before or
after in the innermost tabs, keeping the focus in the rows, while Left
reaches an innermost side column instead. Esc, the Cancel keys, and
Backspace go out one level. At the top, Cancel applies and Backspace does
nothing by default. `[` and `]`
step through the root entries in order, expanding tabs at any depth. Each
side container below the root is one step and reopens at
its remembered entry. A step taken from the rows to a page beside a side
column focuses that column.

The first tab frame on a path is heavy; deeper ones are light. When space is
short, side columns fall back to bars from the inside out, then the tab
frames fall back together. Each bar-mode ancestor below the nearest frame
adds two cells of indentation to the next bar.

### Search within a group

Set `PICK_ROOT_SEARCH` to a nonempty placeholder to search the whole prompt,
or set `PICK_GROUP_SEARCH[k]` for the tab, left tab, or page at
`PICK_GROUP_ID[k]`. For example:

```bash
PICK_TABS=1
pick_group keys 'Keybindings' '' tabs
PICK_GROUP_SEARCH[${#PICK_GROUP_ID[@]} - 1]='Search keybindings…'
pick_group editor 'Editor' keys
PICK_LABEL=('Close tab')
PICK_GROUP=(editor)
PICK_FILTER_TEXT=('cmd+w ⌘W')
```

`/` opens the nearest search box on the current path. Set `PICK_KEYS_SEARCH`
to change this shortcut. Down from a tab bar stops at the selected entry's
box if it has one. Up from a tab bar, the first visible left tab, or the
first visible row opens the nearest box above that stop. Type to narrow the
list and use Backspace to delete one character. Enter returns to the list.
If you opened the box from a tab bar or left column with an arrow key,
Down resumes at that navigation level or at the first stop below the box.
Up returns to the box's parent container, when there is one. From the list
or the shortcut, Down goes to the first row and Up follows that row's usual
Up action. These keys keep the filter. To clear it, reopen its box and press
Esc. Esc in the list still uses the usual navigation.

Each whitespace-separated term must occur somewhere in the row's label,
note, optional `PICK_FILTER_TEXT[i]`, or group labels below the search box,
including left-column section headings. ASCII letters match irrespective of
case. Each box remembers its own query while the prompt is open. Nested
boxes apply all queries on a row's path.

Filtering hides nonmatching rows and the tabs and headings that have no
visible rows. A box with no matches remains reachable if the enclosing
queries would let any of its rows through. Clearing a query returns to the
page and cursor you started from when they are still visible. Other parts
of the prompt and the Submit entry stay available. Hidden rows keep their
values and still participate in dependencies, key clash checks, review,
and submission.

### Favorites in a left column

Set `PICK_GROUP_FAVORITES[k]` to a label to head the left column of the side
container at `PICK_GROUP_ID[k]` with a favorites subhead, shown even when it
holds nothing. While a left tab there has the focus, `f` moves it under the
subhead, and `f` again returns it to its place in its section. Favorites keep
the column's order. The focus stays in place, on the entry that followed the
moved one, or on the one before when none followed; a favorite taken out
passes it to the next favorite, else to the previous one if there is one. A
favorite shows as `section - label`, since left tabs of different sections may
share a label; a narrow column shortens the section first. The column is as
wide as any left tab would be as a favorite, so a change does not move the
panel.
Set `PICK_KEYS_FAVORITE` to change the key; it is bound only when a container
has favorites.

`PICK_FAVORITES` holds the favorites' group IDs; their order there does not
change the order shown. Set it to start with some; the picker keeps it current
after every return, including Cancel, so the caller can store it as a view
preference. A new favorite is appended and a removed one is taken out; other
IDs, including those that name no left tab of such a column, stay as given.
Favorites change no values. Search still matches a favorite by its section's
label, and Prev/next tab still steps over the container as one entry. A
container with no remembered entry opens at its first favorite, as the first
entry shown, also when `PICK_TAB` names it.

## Value rows

`pick_choices` gives each row a list of values and no checkbox: the row always
holds exactly one of them, shown in a column beside the labels.

```bash
PICK_ID=(editor keymap sleep)
PICK_LABEL=('Editor' 'Editor key map' 'Sleep rules')
PICK_VALUES=('installed, update, remove' 'not applied, apply' 'custom, laptop, server')
PICK_OFF=('remove' 'not applied')
PICK_DEPS=('' 'editor')
if pick_choices; then
    printf '%s\n' "${PICK_RESULT[@]}"
fi
```

| Array | Contract |
|---|---|
| `PICK_VALUES` | Comma-separated values, in the order Toggle moves through them; trimmed like `PICK_DEPS`. |
| `PICK_CURRENT` | Value the row starts from. Unset uses the first value. |
| `PICK_CHOICE` | Picked value, input and output. Unset uses the current value. |
| `PICK_OFF` | Comma-separated values that leave the row off. |
| `PICK_WHILE_OFF` | Optional value from `PICK_VALUES` used when a prerequisite is turned off, unless a `PICK_OFF` value is picked. |
| `PICK_RESULT` | Output: the value in effect. |

Toggle, and Prev/next value where they are bound, change the value in place, a changed value is shown in color, and tabs
count the rows that change. A long label is shortened before its value. A note
that does not fit its row is shown in full below the list while focused.

`PICK_DEPS` names prerequisites with the grammar described below, and a
prerequisite is met while its value is not one of its `PICK_OFF` values. While
one is off, a row can only stay at its current value or turn off, and it names
what it requires. For a prerequisite shown elsewhere, its page is named by
its entry labels joined with `: `, skipping side section headings. Turning a
prerequisite off moves the rows that need it to their current off value or else
their first one, and a message names them. A prerequisite that was off from the
start leaves the row's current value alone. `PICK_CHOICE` keeps what was picked,
so a row returns to it when its prerequisites do; pass `PICK_CHOICE` back to
reopen the prompt and act on `PICK_RESULT`. A row with `PICK_DISABLED` keeps its
value whatever its prerequisites hold.

With `PICK_WHILE_OFF`, Toggle offers that value and any `PICK_OFF` values while
a prerequisite is being turned off. Set `PICK_CURRENT` to the `PICK_WHILE_OFF`
value to use it for a row whose prerequisite is already off. List the ordinary
value first in `PICK_VALUES`: that is the fallback when the picked value is
`PICK_WHILE_OFF` and prerequisites are on again.

It uses the `0`/`1`/`2`/`3` return contract of `pick_multiselect`; on `3`,
`PICK_CHOICE` and `PICK_RESULT` hold the unsubmitted state.

### Submit tab and confirmation

With `PICK_TABS=1`, `PICK_SUBMIT_TAB` names a root group without items, shown as
the last tab. It holds two actions, Submit and Cancel, that Toggle runs. Set
`PICK_CONFIRM_PROMPT` to show the before and after values above the actions.
The diff includes changes in all groups, even rows hidden by search. Submit
applies the displayed changes directly:

```bash
pick_group submit 'Submit'
PICK_SUBMIT_TAB=submit
PICK_CONFIRM_PROMPT='Apply these changes?'
PICK_KEYS_TOGGLE=(Space Enter)
PICK_KEYS_SUBMIT=()
```

The empty Submit binding leaves Enter for Toggle. A separate Submit shortcut
first takes you to the preview if you're on another tab.

`PICK_SUBMIT_ACTIONS` replaces Submit and Cancel with its labels, in its order.
Each acts as Submit, waiting for the review and refused with it, unless
`PICK_SUBMIT_CANCEL` holds 1 at its index, which makes it act as Cancel. The
Submit shortcut opens the tab at its first action. On return,
`PICK_SUBMIT_CHOSEN` holds the position of the action that ended the picker,
or -1 when a key or signal did, so two actions that both submit can be told
apart. Their number is fixed when the picker opens, but labels are read at
every draw, so `PICK_ON_CHANGE` may change them:

```bash
PICK_SUBMIT_ACTIONS=('Save' 'Save and quit' 'Quit')
PICK_SUBMIT_CANCEL=([2]=1)
on_change() {
    local i
    PICK_SUBMIT_ACTIONS[2]='Quit'
    for i in "${!PICK_RESULT[@]}"; do
        [[ ${PICK_RESULT[i]} == "${PICK_CURRENT[i]}" ]] || PICK_SUBMIT_ACTIONS[2]='Discard changes and quit'
    done
}
PICK_ON_CHANGE=on_change
```

After a submit, the caller can call `pick_choices` again with `PICK_CURRENT`
set to the applied values; `PICK_TAB` still names the submit tab, so it opens
there.

On top tabs, Up from Submit enters the bottom of the diff; Up and Down scroll
while the actions stay visible. Up at the top returns to the tab bar, and
Down at the bottom returns to Submit. Esc or Backspace returns to the tab bar.

Without a submit tab, the diff still opens in a separate confirmation: Up and
Down scroll, Left and Right choose Submit or Back, and Enter or Space runs
the chosen action.

| Variable | Contract |
|---|---|
| `PICK_CONFIRM_PROMPT` | The title above the diff. Empty submits without a diff. |
| `PICK_REVIEW` | Synchronous function called before the diff is shown. Reads `PICK_RESULT`; nonzero refuses submission. |
| `PICK_REVIEW_START` | On a submit tab, replaces `PICK_REVIEW`. Launch the worker command directly in the background with its input and output redirected and set `PICK_REVIEW_PID` to its PID. Leave it empty for no job. Nonzero refuses immediately. |
| `PICK_REVIEW_FINISH` | Takes the command's exit status (`0` if no job ran) and returns the review status. Receives `cancel` for cleanup after the picker kills and reaps the command. |
| `PICK_REVIEW_NOTE` | Text a review adds below a row. That row is included even if its value is unchanged. |
| `PICK_REVIEW_MESSAGE` | The reason a review refused submission. |

Review hooks run in the caller shell without reading or writing to the terminal.
While a background review runs, the preview shows “Reviewing changes…” and
Submit waits for the result. Switching tabs, leaving with Esc or Backspace, or
canceling the picker cancels the running job. Leaving the Submit item in a
left column cancels it too. A completed result is reused until values change.

### Edit rows, formats, and columns

An edit row takes text from a function instead of moving through a list. It
mixes with other rows and shares their tabs, prerequisites, and result.

| Array | Contract |
|---|---|
| `PICK_EDIT` | Function Edit runs for the row, as `function <row index>` in the calling shell. It finds the row's value in `PICK_VALUE`, sets `PICK_VALUE`, and returns `0` to change the row; another status leaves it. It must not print, read standard input, or start another prompt, because the prompt still owns the terminal. |
| `PICK_LINK` | ID of another row. Toggle and Edit on this row open that row's page and move the focus to it instead of changing this row; Prev/next value does nothing here. |
| `PICK_VALUES` | For an edit row, the fixed values offered beside an edited one; may be empty. |
| `PICK_FORMAT` | Function that shows the row's value, as `function <value> <row index>`; it sets `PICK_TEXT`. Every change shows all values again, so it may show what other rows hold. |
| `PICK_LABEL_STYLE` | `strong`, `warning`, `error`, or `muted`: the label in bold, in the warning or error color, or dim like a note; also on a read-only row; bold too while the row has the focus. |
| `PICK_ON_CHANGE` | Function run as `function <row index>` after a row takes a value by Toggle, Prev/next value, or Edit, and once as `function` before the first draw, with `PICK_RESULT` settled. It may set `PICK_CHOICE` of any row and `PICK_LABEL_STYLE`; the rows then settle again and every row shows again. A choice it sets on an edit row is kept among that row's values as if entered; on another row it must be one of its `PICK_VALUES`. Its own changes do not run it again, and the message names the rows they change. Like `PICK_EDIT`, it must not print, read standard input, or start another prompt. |
| `PICK_CELLS` | Tab-separated text for the columns between the label and the value. |
| `PICK_COLUMNS` | Headers of the label, each cell, and the value, in order. Omitted ones are blank. |
| `PICK_COLUMN_ALIGN` | Alignment at the same positions as the column headers: `left` (default), `center`, or `right`. Labels stay left. The same positions apply to group headers. |
| `PICK_GROUP_COLUMNS` | Tab-separated headers in place of `PICK_COLUMNS` on the pages inside the group at the same index of `PICK_GROUP_ID`; the nearest such group applies. |

For example, `PICK_COLUMN_ALIGN=(left center center)` centers one cell
column and the value column. A centered or right-aligned value column
reserves room for the header, measured choices, and current values when
the page is built. The width stays put while editing on the page; longer
values are shortened, and notes start after the reserved column.

`PICK_CURRENT` and `PICK_CHOICE` of an edit row may be any text. Toggle and
Prev/next value move it through its fixed values, the texts it started from, and
those entered, so no entered one is lost. For a key row these must be keys. Edit,
`e` by default, runs the function; with `PICK_KEYS_EDIT=()`, Toggle runs it instead. An edit row cannot be edited
while a prerequisite is off.

The headers appear where a shown row has cells or an edit function. On a narrow
terminal labels are shortened first, then the cells give way from the last one.

## Keybindings

```bash
source ./bash-prompts.sh
PICK_PROMPT='Which key opens the terminal?'
if pick_keybinding; then
    pick_keybinding_parse "$PICK_VALUE"
    printf '%s: key code %s, flags %s\n' "$PICK_VALUE" "$PICK_KEYBINDING_CODE" "$PICK_KEYBINDING_FLAGS"
fi
```

`PICK_VALUE` holds the key, input and output; an input that could not be entered
means none yet, and entry starts at once. `e` enters another key. It returns `0` on
submission, `1` on cancellation, `2` for invalid input or no interactive
terminal, and `3` on Back.

On macOS a key is pressed in a small window. The window receives what a terminal
cannot, including Globe and Command combinations and the hotkeys macOS itself
uses, which stay off while it has the focus. It accepts the first key that can be
used and closes when that key is released. Esc, its close button, and losing the
focus leave the value as it was; Delete takes the row's off value. Tab, or its
button, goes to typing the key as text. Typing also serves keys no window
receives, other systems, SSH, and a Mac without a window to open.

A key is written `[fn+][ctrl+][option+][shift+][cmd+]name`, with the modifiers in
that order, such as `ctrl+tab`, `cmd+comma`, or `fn+h`. The names are positions on
an ANSI keyboard, so a key does not depend on the input source: `a`-`z`, `0`-`9`,
`minus`, `equal`, `leftbracket`, `rightbracket`, `backslash`, `semicolon`, `quote`,
`grave`, `comma`, `period`, `slash`, `return`, `tab`, `space`, `delete`,
`forwarddelete`, `esc`, `left`, `right`, `up`, `down`, `home`, `end`, `pageup`,
`pagedown`, `help`, `f1`-`f20`, `keypad0`-`keypad9`, `keypaddecimal`, `keypadmultiply`,
`keypadplus`, `keypadclear`, `keypaddivide`, `keypadenter`, `keypadminus`,
`keypadequal`, `keypadcomma`, `section`, `yen`, `underscore`, `eisu`, and `kana`. `fn` is the
Globe key. It is shown with the symbols of macOS, `🌐⌃⌥⇧⌘` and the key.

A key needs Control, Option, Command, or Globe so that it does not type a
character; `f1`-`f20`, `home`, `end`, `pageup`, and `pagedown` stand alone.
Globe does not count for keys macOS marks with it anyway, such as the arrows.
macOS turns Globe with an arrow, Delete, or Return into Home, End, Page Up,
Page Down, Forward Delete, or keypad Enter, and those are the keys entered.

### Keys in value rows

`PICK_EDIT[i]=pick_keybinding` makes a row of `pick_choices` hold a key. Its
`PICK_VALUES` decide whether it can also be off or at its default: the ones in
`PICK_OFF` hold no key, one the row could hold as its keys, such as `ctrl+b`,
holds those, and the others stand for the default.

| Variable | Contract |
|---|---|
| `PICK_KEYBINDING_DEFAULT` | Key of a row while it stands at its default. |
| `PICK_KEYBINDING_SCOPE` | Rows share a key only with rows of the same text; unset is one common scope. |
| `PICK_KEYBINDING_MAX` | Keys a row may hold: `1`, the default, or `2`. |
| `PICK_KEYBINDING_CHECK` | Function called with each key entered and the row index, which is left out on its own. |
| `PICK_KEYBINDING_MESSAGE` | Set by the check: the reason of a refusal or a warning. |

The check runs in the calling shell, where it can read the other rows. It returns
`0` to accept the key and another status to refuse it; entry then continues with
the message. A message with `0` stays below the list until the next action. It
must not print or read standard input. Without a check any key is accepted.

A row with `PICK_KEYBINDING_MAX[i]=2` holds its keys joined with ` | `, such as
`ctrl+b | option+b`, and shows them as `⌃B, ⌥B`. Once it holds a key, Edit asks
below the list what to do: `1` or Enter changes the keys to one new key, `Add
key` enters a second one, and `Remove` drops one of two; Esc leaves the row as
it was. A key added at the default follows the default key. Each key competes
on its own, and the check runs on the key entered.

A key row, and any row with a `PICK_KEYBINDING_DEFAULT`, competes for its key. A
key held by two rows is marked at once and refused on Submit, so two rows can swap
keys. Rows that all stand at a fixed value may share one. `PICK_FORMAT[i]=pick_keybinding_format`
shows a key in a row that is neither edited nor compared, such as a confirmation.

## Alternate screen

`pick_screen <command> [args]` runs a flow of prompts in the calling shell on
the terminal's alternate screen and returns its status. Prompts draw at the top,
and the earlier text comes back when the flow ends, also on exit or a signal.
Without an alternate screen the flow runs inline. The screen has no scrollback,
so print results after it closes. Suspend keys are off while it is open, and
text the flow writes to a terminal's standard error is printed once it closes.

## Dependency-aware selection

`pick_dependencies` preserves the supplied `PICK_STATE`. Selecting an item adds
its prerequisites; merely opening or submitting leaves the initial choices
unchanged, even if that baseline has missing prerequisites.
It accepts an empty result and supports Back, using the same `0`/`1`/`2`/`3`
return contract as `pick_multiselect`. A read-only row stays checked or
unchecked as supplied; a change requiring it to change is refused with its
reason. It can still be focused to read that reason.

```bash
PICK_ID=(base addon bundle)
PICK_LABEL=('Base' 'Add-on' 'Bundle')
PICK_GROUP=(Components Components Presets)
PICK_DEPS=('' 'base' 'addon')
if pick_run; then
    printf 'Selected flags: %s\n' "${PICK_STATE[*]}"
fi
```

`pick_run` starts unchecked and returns `0` on nonempty submission, `1` on
cancellation or failure, preserving the 0.1 return contract. Checking a row
checks its transitive prerequisites. An unchecked row lists what it requires;
a checked row names the selected rows that require it, or `auto` when it was
added automatically. These follow the row's note.

`PICK_DEPENDENCY_MODE=cascade` (the default) lets a prerequisite be unchecked
and also unchecks every selected row that transitively depends on it. Those
removed rows lose their direct and retained automatic selection state.
Other prerequisites remain selected until explicitly unchecked.

`PICK_DEPENDENCY_MODE=lock` instead keeps a selected prerequisite locked
while a selected row requires it. Automatic choices remain checked after
becoming unlocked, until explicitly unchecked. Unknown mode names produce
an input error. This option affects `pick_run` and `pick_dependencies`.

`PICK_DIRECT` records explicit choices, `PICK_AUTO` retains automatic
choices, and `PICK_STATE` contains the combined selection. `pick_close`
computes this closure without opening the UI: set `PICK_DIRECT` and clear
`PICK_AUTO` for a fresh selection. It returns `0` on success or `1` on an
invalid graph, leaving the selection unchanged on failure.

`PICK_DEPS` contains comma-separated IDs of earlier rows. Tokens are trimmed;
referenced IDs are nonempty, comma-free, and have no leading/trailing spaces
or tabs. Display labels are independent of this grammar. Ordered edges make
this dependency contract acyclic. Selected dependencies must be available.

## Styles

Each part of a prompt has one look, following the text roles of
[teakit](https://github.com/undervoke/teakit):

| Part | Look |
|---|---|
| Title | Bold cyan |
| Group header | Cyan |
| Focused row | Bold |
| Active tab | Bold, or bold underline without the frame; reverse video while its row has the focus |
| Changed value | Yellow |
| Key that two rows share | Red |
| Column header, note, read-only row, separator, key hint | Dim |
| Message that other rows changed too | Yellow |
| Message that refuses an action | Red |

Checked rows differ only by `[x]`. A nonempty `NO_COLOR` or `TERM=dumb`
produces plain text; without color capability only bold and dim apply.

## Keys

All interactive APIs read their active bindings at the start of each call.
Single selection uses Up, Down, Submit, Back, and Cancel; multi-selection
also uses Toggle, All, and Clear, and value rows use Toggle, Edit, and Prev/next
value. With a root tab bar or left column, Left/Right and Prev/next tab keys
also navigate the layout; value rows also use Left/Right on the separate
confirmation. Prev/next group jumps are available in every interactive API.
`pick_dependencies` supports Back; the compatibility entry point `pick_run`
leaves it unbound.
Defaults are initialized when the library is sourced:

```bash
PICK_KEYS_UP=(Up k)
PICK_KEYS_DOWN=(Down j)
PICK_KEYS_PREV_GROUP=(PgUp)
PICK_KEYS_NEXT_GROUP=(PgDn)
PICK_KEYS_PREV_TAB=('[')
PICK_KEYS_NEXT_TAB=(']')
PICK_KEYS_LEFT=(Left h)
PICK_KEYS_RIGHT=(Right l)
PICK_KEYS_PREV_VALUE=()
PICK_KEYS_NEXT_VALUE=()
PICK_KEYS_TOGGLE=(Space)
PICK_KEYS_EDIT=(e)
PICK_KEYS_ALL=(a)
PICK_KEYS_CLEAR=(n)
PICK_KEYS_SUBMIT=(Enter)
PICK_KEYS_CANCEL=(q Q Esc)
PICK_KEYS_BACK=()
PICK_KEYS_LEAVE=(Backspace)
```

Assign an array after sourcing to replace that action's bindings. Multiple
elements are aliases; matching is case-sensitive. For example:

```bash
PICK_KEYS_UP=(Up w)
PICK_KEYS_DOWN=(Down s)
PICK_KEYS_TOGGLE=(Space x)
PICK_KEYS_SUBMIT=(Enter f)
```

A token is one printable ASCII character or one of `Up`, `Down`, `Left`,
`Right`, `PgUp`, `PgDn`, `Space`, `Enter`, `Esc`, `Tab`, `Shift+Tab`,
`Backspace`, `Cmd+Enter`, `Option+Enter`. A literal space normalizes to `Space`. Arrow tokens recognize
unmodified CSI and SS3 terminal sequences. `Cmd+Enter` is `CSI 13;9u`, which
requires a custom terminal key mapping; tmux can pass it on as `Option+Enter`.
`Option+Enter` is Esc followed by Enter and requires the terminal to send
Option as Meta (iTerm2's “Esc+” or Terminal.app's “Use Option as Meta key”).
Windows Terminal uses Alt+Enter to toggle full screen by default.
Empty arrays disable an action. Unmapped keys have no effect. Each key
belongs to one action; repeated aliases within that action are deduplicated.

`PICK_WRAP_NAVIGATION` applies to item up/down actions, including configured
aliases, and defaults to `1`: Down from the last row wraps to the first, and
Up from the first wraps to the last, by way of the tabs where there are any. Set it
to `0` to retain bounded movement.
A caller with a previous prompt sets `PICK_BACK=1`: Cancel then returns `3`,
as Back does, so Esc and `q` step back through its own sequence of prompts,
and only its first prompt cancels. Back is unbound by default. Leave adds
aliases for going up one level in a layout or returning from submit review to
the rows. Esc and the Cancel keys go up one level in a layout before Cancel
applies, and Esc does so regardless of its other binding. To assign Backspace
to another action, first remove it from Leave. Unknown tokens or conflicting actions
fail before opening the UI: `pick_run` returns `1` and the others return `2`.

The hint below the list shows the active bindings, and a message appears above it until the next action; both wrap to the terminal width. The actions have these semantics:

| Action | `pick_select` | `pick_multiselect` | `pick_run` |
|---|---|---|---|
| Up / down | Move highlight | Move | Move |
| Prev / next group | Jump at `PICK_GROUP_JUMP_DEPTH`, or move a page without a group there | Jump | Jump |
| Toggle | — | Toggle | Toggle with cascading deselection, or refuse a locked row in lock mode |
| All | — | Select editable rows | Select editable rows if closure succeeds |
| Clear | — | Clear editable rows | Clear editable direct choices; retain automatic choices |
| Submit | Return highlighted ID | Submit, including empty | Submit a nonempty selection |
| Back | Return `3` with the highlighted ID | Return `3` with current flags | — |
| Cancel | Cancel, or return `3` with `PICK_BACK=1` | Cancel, or return `3` with `PICK_BACK=1` | Cancel |

`pick_dependencies` uses the dependency actions above, accepts an empty Submit,
and returns `3` on Back with the current flags. Read-only checkbox states are
preserved by Toggle, All, Clear, and dependent deselection.

`pick_choices` moves the focused row to its next allowed value on Toggle and Next
value and to the previous one on Prev value, which are unbound by default, and
edits it on Edit, which on a row that cannot be edited does what Toggle does. It submits any values but a shared key,
after the confirmation if there is one, and returns `3` on Back. Prev/next tab keys
wrap around. `pick_keybinding` uses Toggle, Submit, Back, and Cancel;
while a key is typed, Enter takes it, Esc leaves it, and letters are text.

A lone Esc takes effect after 0.1 seconds, which distinguishes it from an
escape sequence.
Ctrl-C remains a terminal signal handled through the caller's INT handler.
The terminal and caller INT/TERM handlers are restored on exit. Long rows,
including the prompt, are clipped using estimated UTF-8 display widths.
Common CJK, Hangul, and emoji characters count as two cells. Narrow symbols,
combining marks, and joined emoji can be overcounted and clipped early.
This is not full Unicode width calculation: terminals configured to render
ambiguous-width characters as wide can still wrap those rows.

## Helpers

- `pick_leave [title [stay [leave]]]` asks whether to leave and lose what
  changed, as a caller does when Cancel ends its first prompt with changes to
  lose. It starts on Stay, so Enter stays; Esc, `q`, and `Q` leave, and `1`
  and `2` choose. These keys are its own, whatever the caller binds, and
  Up/k and Down/j move. It returns `0` to leave, `1` to stay, and `2` without
  a terminal. The title defaults to `Leave without submitting?`.
- `pick_find_id <id>` / `pick_find_label <label>` print the first matching
  index, or `-1` if absent. Labels need not be unique; IDs are unique.
- `pick_selected_indices` fills `PICK_SELECTED_INDICES` with the indices of
  included rows whose `PICK_STATE` is `1`, in input order; it is empty when
  nothing is selected. It reads the current arrays, so it also applies after
  `pick_close`.
- `pick_required_by <index>` fills `PICK_REQUIRED_BY_INDICES` with the indices
  of included, selected rows whose `PICK_DEPS` name that row, in input order,
  in either dependency mode. It reads the current arrays.
- `pick_locked_by <index>` prints labels of selected immediate dependents in
  lock mode, or nothing in cascade mode.
- `pick_keybinding_parse <text>` reads a key in any modifier order and case, with
  common aliases such as `command+enter`. It sets `PICK_KEYBINDING_VALUE` to the
  key as written above, `PICK_KEYBINDING_KEY` to its name, `PICK_KEYBINDING_CODE` to its
  virtual key code, `PICK_KEYBINDING_FLAGS` to its modifier flags, with the Globe flag
  for keys macOS always marks with it, and `PICK_KEYBINDING_CHAR` to the code of the
  character the key types unshifted, or `65535`. It returns `1` for other text, with
  the reason in `PICK_KEYBINDING_ERROR`.
- `pick_keybinding_decode <code> <flags>` sets the same variables from a virtual key
  code and modifier flags, leaving Globe out for keys macOS always marks with it.
  It returns `1` for a code without a name.
- `pick_keybinding_format <text>` sets `PICK_TEXT` to the symbols of a key, or of
  modifiers alone, and of keys joined with ` | ` separated by `, `; other text
  stays as it is.
- `pick_split_csv <text>` fills `PICK_SPLIT` with trimmed fields, retaining
  leading, middle and trailing empty fields. Empty input yields no fields.
- `PICK_VERSION` identifies the API version. Other `pick_*` functions and
  `PICK_*` variables are internal.

## Interactive examples

Run `./demo` from the repository root. The launcher uses `pick_select`, with
the examples of input elements and those of layouts and containers under their
own headers: move to an example with Up/Down and press Enter to run it immediately.
The example runs in place and prints its result, and the launcher reopens
below it with that item still highlighted. Press `q` or Esc there to exit.
Use a name to run an example directly and return its exit status:

```bash
./demo
./demo --list
./demo select
./demo checkbox
./demo dependencies
./demo lock
./demo choices
./demo keybinding
./demo keys
./demo tabs
./demo subtabs
./demo lefttabs
./demo embedded
./demo nested
./demo separators
./demo wizard
./demo screen
./demo containers
NO_COLOR=1 ./demo checkbox
```

Sources are in `examples/`; each script can also be run directly with Bash.
The examples display a prompt and print its result. `select` shows single
selection with an initial focus; `checkbox` shows initial checked state,
repeated labels with distinct IDs, and notes. `dependencies` shows
transitive automatic selection and cascading deselection, then prints each
selected ID as direct or auto with the selected IDs that require it; `lock`
shows the alternative locking behavior. `choices` shows value rows in tabs,
with rows that turn off with what they require and a submit tab with a diff; `tabs` keeps the
default keys; `subtabs` shows a tab
whose sub-tabs share that frame, with headers inside a sub-tab; `lefttabs` shows
tabs in a left column with a submit item, where a unified key sets the key of
every application that is not locked, labels warn where they differ, and a
locked one is red; `embedded` shows such a column inside a sub-tab, beside an
ordinary sub-tab and tabs, with column headers of its own; `keybinding` shows a key per row
in columns, with a check and a row of two keys, and a key on its own. `nested` demonstrates four levels,
parent counts, tail ordering, separators inside and between groups, and
PgUp/PgDn group jumps at depth 2; `separators` demonstrates dividers in a
single-select list without groups. `containers` opens a tab bar inside a
left column inside a root tab.

`examples/wizard.sh` asks two `pick_multiselect` steps and a `pick_select`
review. Enter moves to the next step; Esc or `q` (with `PICK_BACK=1` from the
second step on) returns to the previous one with its answers kept. The review
lists each answer: Enter on one reopens that step, and Enter or Esc there
returns to the review; Enter on Finish prints the result. Esc on the first
step cancels, asking with `pick_leave` first when an answer changed. The
script keeps its own answers and step order; the library supplies the prompts,
the Back return status, and the leave question.

`examples/keys.sh` uses w/s or arrows to move, x/Space to toggle,
uppercase A/C to select/clear all, f/Enter to submit, and z/Esc to cancel.
The replaced j/k, a/n and q/Q bindings are inactive in this example.

## Build and release

`bash scripts/bundle.sh` regenerates the standalone `dist/bash-prompts.sh`
from `lib/bash-prompts.sh` and `lib/bash-prompts/`; the output is
deterministic and ignored by Git. To publish, set `PICK_VERSION`, add the
version's section to [CHANGELOG.md](CHANGELOG.md), then push the matching tag
(`v0.19.0` for `"0.19.0"`): the release workflow rebuilds the bundle, checks
it, and attaches `bash-prompts.sh` and `LICENSE` to the GitHub Release, with
that section as its notes.

## License

MIT; see [LICENSE](LICENSE).
