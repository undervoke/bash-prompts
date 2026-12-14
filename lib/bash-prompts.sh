# bash-prompts: grouped selection for Bash 3.2.
#
# SPDX-License-Identifier: MIT
#
# Public API (other pick_* / PICK_* names are internal):
# Input arrays are parallel, dense, zero-based.
#   PICK_ID[i]      unique identity; if unset, uses PICK_LABEL[i].
#   PICK_LABEL[i]   display text.
#   PICK_NOTE[i]    optional muted text after the label, such as a status.
#   PICK_GROUP[i]   group ID, or single-level text without group definitions.
#   PICK_GROUP_ID / PICK_GROUP_LABEL / PICK_GROUP_PARENT / PICK_GROUP_LAYOUT:
#     parallel group definitions; empty parent is the root, unset label uses ID.
#   PICK_GROUP_LAYOUT: empty or inline shows rows and headers. tabs makes its
#     child groups tabs. side makes its children section headers and their
#     children left tabs. A container owns the root or a tab or left-tab entry,
#     not a section or a group among the rows. Each path has up to 4 containers
#     including the root. Items belong on inline pages, not in containers or
#     directly in side sections. A nonempty layout overrides the legacy lists.
#   PICK_ROOT_SEARCH and PICK_GROUP_SEARCH[k] are search placeholders for
#     the root and the tab, left tab, or page at PICK_GROUP_ID[k], respectively.
#     PICK_FILTER_TEXT[i] adds to a row's searchable text.
#   PICK_GROUP_FAVORITES[k] label of a favorites subhead atop the left column
#     of the side container at PICK_GROUP_ID[k]. The Favorite key there moves
#     the focused left tab under it, as 'section - label', or back.
#   PICK_GROUP_DESCRIPTION[k] text beside the left tab at PICK_GROUP_ID[k]
#     while its column's panel is hidden.
#   PICK_GROUP_OPENS[k] 1 makes the group at PICK_GROUP_ID[k], a tab or left
#     tab without items, an entry that opens a screen: Toggle, Edit, or Submit
#     on it or on its empty page returns 4 with PICK_TAB set to its ID. The
#     caller shows its screen, may add rows or groups, and calls the prompt
#     again, which starts on that entry with the values it returned. Such
#     entries follow the entries with rows among their siblings.
#   PICK_FAVORITES  left-tab group IDs under a favorites subhead, shown in
#     the column's order: input/output, current after every return. A new one
#     is appended; IDs not shown stay as given.
#   PICK_MAX_GROUP_DEPTH: maximum parent-chain depth (default 8).
#   PICK_GROUP_JUMP_DEPTH: structural depth targeted by prev/next group
#     jumps (default 1; root groups are depth 1).
#   PICK_GROUP_TAIL: group IDs rendered last among their siblings.
#   PICK_SEPARATOR_BEFORE / PICK_SEPARATOR_LABEL: parallel display-only
#     separators, anchored before item IDs; an empty anchor appends one.
#     An empty label draws a line. Excluded anchors hide their separators.
#   PICK_VALID[i]   1 includes a row, 0 excludes it; unset means 1.
#   PICK_DISABLED[i] optional reason a visible checkbox cannot change.
#   PICK_FOCUSABLE[i] 0 keeps the row visible while focus navigation skips
#     it; unset means 1. The picker keeps its value in place. A page of
#     only such rows behaves as empty. PICK_FORMAT still runs, so such a
#     row may mirror other rows without reporting a change.
#   PICK_STATE[i]   0/1 selected state: input/output for pick_multiselect.
#   PICK_VALUE      single selection input/output ID; unset starts at first row.
#   PICK_PROMPT     one line shown above the list; unset uses a generic title.
#   PICK_TABS       1 makes the root a tabs container.
#   PICK_LEFTTABS   1 makes the root a side container in place of PICK_TABS.
#     Otherwise, a legacy list of root tab or sub-tab IDs that hold columns.
#   PICK_LEFTTABS_FRAME 1 also frames a root side container, with PICK_PROMPT
#     on the top border.
#   PICK_BACK       1 when the caller has a previous prompt: Cancel returns 3,
#     as Back does, instead of 1.
#   PICK_NUMBERS    1 numbers the rows of pick_select, pick_multiselect, and
#     pick_dependencies; a digit moves to its row and chooses it in
#     pick_select.
#   PICK_TAB        input: a group ID on the path to a page, opening its first
#     page if no entry is remembered. Unknown IDs start at the first page.
#     Output: the active page's group ID.
#   PICK_SUBTABS    legacy list of root tab IDs that hold tabs.
# Value rows (pick_choices) additionally use:
#   PICK_VALUES[i]  comma-separated values; a row always holds one of them.
#   PICK_CURRENT[i] value the row starts from; unset uses the first value.
#   PICK_CHOICE[i]  picked value: input/output; unset uses the current value.
#   PICK_OFF[i]     comma-separated values that leave the row off for the
#     rows whose PICK_DEPS name it.
#   PICK_WHILE_OFF[i] optional value from PICK_VALUES, used when a prerequisite
#     is turned off or the row starts at that value with a prerequisite off.
#     Only PICK_OFF values can override it while it applies. With prerequisites
#     on, a choice of this value falls back to the first value in PICK_VALUES.
#   PICK_RESULT[i]  output: value in effect after prerequisites.
#   PICK_HIDDEN[i]  1 hides a row: it is not drawn, takes no focus, and is
#     left out of the key check and the list of changes. It keeps its value
#     and stays a prerequisite.
#   PICK_DEPS_HIDE  1 hides a row while one of its prerequisites is off or
#     hidden this way, and such a prerequisite counts as off for it. A row
#     hidden this way still shows in the list of changes.
#   PICK_DEPS_TREE  1 draws tree branches before a row whose prerequisite is
#     shown in the same group, under the last such prerequisite.
#   PICK_EDIT[i]    function that Edit runs with the row index, such as
#     pick_keybinding. It reads and sets PICK_VALUE and returns 0 to change the
#     row. PICK_VALUES are then fixed values beside the edited one, and
#     PICK_CURRENT and PICK_CHOICE may be any text.
#   PICK_LINK[i]    ID of another row: Toggle and Edit move the focus to it,
#     opening its page, instead of changing this row.
#   PICK_FORMAT[i]  function that shows the value: sets PICK_TEXT from the value
#     in $1 and the row index in $2. Every change shows all values again, so
#     it may show what other rows hold.
#   PICK_LABEL_STYLE[i] strong, warning, error, or muted: the label in
#     bold, in the warning or error color, or dim like a note; also on a
#     read-only row; bold too while the row has the focus.
#   PICK_DETAIL[i]  lines shown dim below the row while it has the focus,
#     separated by newlines. Each is a label, then tab-separated marks: mark k
#     starts under part k of the shown value, the parts being separated by
#     ', ' as keys are. Marks past the last part are left out.
#   PICK_VALUE_ERROR[i] space-separated positions, from 0, of the parts of the
#     shown value to draw in the error color.
#   PICK_ON_CHANGE  function run with the row index after a row takes a value,
#     and once without one before the first draw, with PICK_RESULT settled.
#     It may set PICK_CHOICE of any row, which an edit row keeps as if it had
#     been entered, PICK_LABEL_STYLE, and PICK_HIDDEN; the rows then settle
#     again and show again. Its own changes do not run it again.
#   PICK_SUBMIT_TAB empty root group shown as the last entry: a tab with
#     Submit and Cancel rows, or a side item that submits on Toggle or Edit.
#     It is then the only way to submit; Submit on other rows does what Edit
#     does.
#   PICK_SUBMIT_ACTIONS labels of the submit tab's rows, in order, in place of
#     Submit and Cancel; read at each draw. PICK_SUBMIT_CANCEL[k]=1 makes row
#     k act as Cancel, the others act as Submit.
#   PICK_SUBMIT_CHOSEN output: the position of the submit tab's row that ended
#     the picker, or -1 when a key or signal ended it.
#   PICK_CONFIRM_PROMPT title for the list of all changed rows. On a submit
#     tab the list shows in place and Submit submits directly; without a tab
#     it opens a separate confirmation. Empty submits without a list.
#   PICK_REVIEW     synchronous function that reads PICK_RESULT before the
#     list shows. A nonzero status refuses with PICK_REVIEW_MESSAGE.
#   PICK_REVIEW_START for an inline review, replaces PICK_REVIEW. Starts a
#     background command with input/output redirected and sets PICK_REVIEW_PID
#     to its PID. Leave it empty for no job; nonzero refuses immediately.
#   PICK_REVIEW_FINISH called with the job's exit status (0 if no job) to fill
#     notes and return the review status, or 'cancel' to clean up after the
#     picker kills and reaps it. The result is reused until values change.
#   PICK_REVIEW_NOTE[i] review text below a row; includes it even if unchanged.
#   PICK_CELLS[i]   tab-separated columns between the label and the value.
#   PICK_COLUMNS    headers of the label, the cells, and the value.
#   PICK_COLUMN_ALIGN[i] left (default), center, or right at the same
#     positions as the headers, including group headers. Labels stay left.
#   PICK_GROUP_COLUMNS[k] tab-separated headers in place of PICK_COLUMNS on the
#     pages inside the group PICK_GROUP_ID[k]; the nearest such group applies.
# Keys (pick_keybinding, and rows edited by it) additionally use:
#   PICK_KEYBINDING_DEFAULT[i] key of a row at a fixed value that is neither
#     off nor keys the row could hold, which hold themselves.
#   PICK_KEYBINDING_SCOPE[i] rows compete for a key within the same scope.
#   PICK_KEYBINDING_MAX[i] keys a row may hold, 1 (default) or 2. With 2,
#     Edit first offers to change the keys, add one, or remove one.
#   PICK_KEYBINDING_CHECK function called with a key entered and the row index;
#     a nonzero status refuses it. PICK_KEYBINDING_MESSAGE is its message.
#   A key is [fn+][ctrl+][option+][shift+][cmd+]name, such as ctrl+tab.
#   A row's keys are joined with ' | ', such as 'ctrl+b | option+b'.
# Dependency API additionally uses:
#   PICK_DEPS[i]    comma-separated IDs of earlier rows; tokens are trimmed.
#   PICK_DIRECT[i]  explicit choices.
#   PICK_AUTO[i]    retained automatic choices.
#   PICK_DEPENDENCY_MODE: cascade (default) or lock.
#     cascade: unchecking a prerequisite also unchecks its dependents.
#     lock: a selected prerequisite stays locked while required.
#   IDs referenced by PICK_DEPS must be nonempty, comma-free, and have no
#   leading/trailing spaces or tabs. Display labels have no such token rule.
#
# pick_group <id> [label [parent-id [layout]]]: appends a group definition.
# pick_separator [before-id [label]]: appends a display-only separator.
# pick_select: single choice; Up/Down moves focus, Submit returns its ID in
#   PICK_VALUE. A provided initial ID must identify an included row.
# pick_multiselect: grouped checkboxes, retaining incoming PICK_STATE.
#   Empty submission is valid.
# Both return 0 submitted, 1 cancelled, 2 on invalid input or no interactive
# terminal, 3 when a Back key was pressed, 4 when an entry of PICK_GROUP_OPENS
# was opened. Read results on 0; on 3 and 4 they hold the unsubmitted state at
# that moment.
# pick_dependencies: retains PICK_STATE, with live prerequisites on selection,
# empty submission and Back. Returns the same 0/1/2/3/4 statuses as
# multiselect.
# pick_choices: one value per row, with the same 0/1/2/3/4 statuses. While a
#   prerequisite is off, a row can only stay at its current value or turn off;
#   turning a prerequisite off uses PICK_WHILE_OFF if set, else turns the row off.
#   A key that two rows share is refused on submission.
# pick_keybinding: one key combination in PICK_VALUE, with the same statuses.
# pick_leave [title [stay [leave]]]: asks whether to leave and lose what
#   changed, starting on Stay. Its keys are its own: Up/k, Down/j, Enter, 1
#   and 2, and Esc, q, and Q, which leave. Returns 0 to leave, 1 to stay,
#   and 2 without a terminal.
# pick_run: dependency-aware selection, starting with nothing checked.
#   Live closure, dependency-mode deselection, retained auto choices, and
#   nonempty submission.
#   Returns 0 submitted, 1 on cancellation or failure (0.1 compatibility).
# pick_close: noninteractive dependency closure from DIRECT + retained AUTO.
#   Returns 0 or 1; failed closure leaves selection state unchanged.
# pick_screen <command> [args]: runs a flow of prompts on the alternate screen
#   and returns its status. The screen closes however the flow ends.
# pick_find_id / pick_find_label <value>: print index or -1.
# pick_selected_indices: fills PICK_SELECTED_INDICES with included rows whose
#   PICK_STATE is 1, in input order.
# pick_required_by <index>: fills PICK_REQUIRED_BY_INDICES with included,
#   selected rows whose PICK_DEPS name that row, in input order, in any mode.
# pick_locked_by <index>: print labels of selected immediate dependents
#   in lock mode; print nothing in cascade mode.
# pick_keybinding_parse <text> / pick_keybinding_decode <code> <flags>: set
#   PICK_KEYBINDING_VALUE, _KEY, _CODE, _FLAGS, and _CHAR; 1 sets _ERROR.
# pick_keybinding_format <text>: sets PICK_TEXT to the symbols of a key, or
#   of keys joined with ' | ', separated by ', '.
# pick_split_csv <text>: fills PICK_SPLIT, trimming tokens and preserving
#   empty tokens, including a trailing one; empty input means no tokens.
#
# Optional keys (arrays; assign after sourcing, each replaces its action's keys):
#   PICK_KEYS_UP=(Up k)          PICK_KEYS_DOWN=(Down j)
#   PICK_KEYS_PREV_GROUP=(PgUp)  PICK_KEYS_NEXT_GROUP=(PgDn)
#   PICK_KEYS_LEFT=(Left h)      PICK_KEYS_RIGHT=(Right l)
#   PICK_KEYS_PREV_VALUE=()      PICK_KEYS_NEXT_VALUE=()
#   PICK_KEYS_TOGGLE=(Space)     PICK_KEYS_EDIT=(e)
#   PICK_KEYS_ALL=(a)            PICK_KEYS_CLEAR=(n)
#   PICK_KEYS_SUBMIT=(Enter)     PICK_KEYS_CANCEL=(q Q Esc)
#   PICK_KEYS_BACK=()            PICK_KEYS_LEAVE=(Backspace)
#   PICK_KEYS_SEARCH=('/')      active only with a search box on the path
#   PICK_KEYS_FAVORITE=(f)      bound only with PICK_GROUP_FAVORITES
# Elements are a single printable ASCII character or one of:
#   Up Down Left Right PgUp PgDn Space Enter Esc Tab Shift+Tab Backspace
#   Cmd+Enter Option+Enter. A terminal sends Cmd+Enter only when it is set to.
# Empty arrays disable an action. A key may belong to only one action.
# Leave goes out one level in a layout or returns from submit review.
# Esc and the Cancel keys go out one level in a layout before Cancel applies.
# Prev/next group focus the first focusable item of the adjacent group at
# PICK_GROUP_JUMP_DEPTH; an item above that depth moves to the nearest group
# in that direction. Without such a group they move a page of rows. Ctrl-C
# remains a terminal signal. The map is read on each interactive call.
# PICK_WRAP_NAVIGATION applies to item up/down actions, including
# configured aliases (default 1). Down from the last row wraps to the
# first, and Up from the first wraps to the last; 0 retains bounded
# movement.
# Toggle and Prev/next value move a value row through its values. Edit runs
# its edit function, and on other rows does what Toggle does; without Edit
# keys Toggle edits. Both run an action on a submit entry. In a tab bar
# Left/Right switch entries, from the rows of its page too; Down, Toggle,
# Edit, and Submit go one level in, and Up goes out. In a left column Up/Down
# switch entries, Toggle shows or hides the panel beside it, Right, Edit, and
# Submit go in, Esc hides the panel before going out, and Up from the first
# entry or Left reaches its parent. A column starts with the focus and its
# panel hidden, and shows the panel once the focus goes in. Up from the first row focuses the
# innermost tab bar; Left from rows focuses their left column instead, when
# that is the innermost container. Esc and the Cancel keys go out a level,
# or cancel at the top, returning 3 with PICK_BACK.
# All and Clear bindings apply only to multiselect and dependencies.
# Back applies to every entry point but pick_run.
#
# Styles are fixed by role: bold cyan title, cyan group headers, bold focused
#   row, bold active tab (underlined without its frame, reversed while its row
#   has the focus), yellow changed value and warning, dim column headers, notes, read-only rows, separators and key hint, red error and
#   shared key. Nonempty NO_COLOR or TERM=dumb gives plain text; missing color
#   capability omits colors while supported bold and dim remain.
# Prompts draw inline at the cursor and erase themselves when they end, also
#   on the alternate screen.
# The API uses one active PICK_* state in the calling Bash process.
PICK_VERSION="0.31.0"

PICK_ID=()
PICK_LABEL=()
PICK_NOTE=()
PICK_GROUP=()
PICK_GROUP_ID=()
PICK_GROUP_LABEL=()
PICK_GROUP_PARENT=()
PICK_GROUP_LAYOUT=()
PICK_ROOT_SEARCH=
PICK_GROUP_SEARCH=()
PICK_FILTER_TEXT=()
PICK_GROUP_FAVORITES=()
PICK_FAVORITES=()
PICK_MAX_GROUP_DEPTH=8
PICK_GROUP_JUMP_DEPTH=1
PICK_WRAP_NAVIGATION=1
PICK_BACK=0
PICK_NUMBERS=0
PICK_GROUP_TAIL=()
PICK_TABS=0
PICK_TAB=
PICK_SUBTABS=()
PICK_LEFTTABS=()
PICK_LEFTTABS_FRAME=0
PICK_SUBMIT_TAB=
PICK_SUBMIT_ACTIONS=()
PICK_SUBMIT_CANCEL=()
PICK_SUBMIT_CHOSEN=-1
PICK_CONFIRM_PROMPT=
PICK_REVIEW=
PICK_REVIEW_START=
PICK_REVIEW_FINISH=
PICK_REVIEW_NOTE=()
PICK_REVIEW_MESSAGE=
PICK_SEPARATOR_BEFORE=()
PICK_SEPARATOR_LABEL=()
PICK_DEPS=()
PICK_DEPS_HIDE=0
PICK_DEPS_TREE=0
PICK_VALID=()
PICK_DISABLED=()
PICK_FOCUSABLE=()
PICK_LINK=()
PICK_DIRECT=()
PICK_STATE=()
unset PICK_VALUE
PICK_AUTO=()
PICK_VALUES=()
PICK_CURRENT=()
PICK_CHOICE=()
PICK_OFF=()
PICK_WHILE_OFF=()
PICK_RESULT=()
PICK_EDIT=()
PICK_FORMAT=()
PICK_LABEL_STYLE=()
PICK_DETAIL=()
PICK_VALUE_ERROR=()
PICK_COLUMNS=()
PICK_COLUMN_ALIGN=()
PICK_GROUP_COLUMNS=()
PICK_HEADS=()
PICK_CELLS=()
PICK_KEYBINDING_DEFAULT=()
PICK_KEYBINDING_SCOPE=()
PICK_KEYBINDING_CHECK=
PICK_KEYBINDING_MESSAGE=
PICK_KEYBINDING_ERROR=
PICK_KEYBINDING_VALUE=
PICK_KEYBINDING_KEY=
PICK_KEYBINDING_CODE=
PICK_KEYBINDING_FLAGS=
PICK_KEYBINDING_CHAR=
PICK_TEXT=
PICK_SPLIT=()
PICK_SELECTED_INDICES=()
PICK_REQUIRED_BY_INDICES=()
PICK_FOCUS=()
PICK_FLOCK=()
PICK_CURSOR=0
PICK_OFFSET=0
PICK_MSG=
PICK_MSG_STYLE=
PICK_FIELD=
PICK_ROW_MENU=()
PICK_GID=()
PICK_GLABEL=()
PICK_GPARENT=()
PICK_GDEPTH=()
PICK_GLEVEL=()
PICK_GCHILDREN=()
PICK_GLINKED=()
PICK_GROW=()
PICK_IGROUP=()
PICK_ROOT=0
PICK_LAYOUT_KIND=()
PICK_ENTRIES=()
PICK_ENTRY_AT=()
PICK_ENTRY_OF=()
PICK_ENTRY_POS=()
PICK_FIRST_PAGE=()
PICK_PAGE_NAME=()
PICK_ITEM_PAGE=()
PICK_PATH=()
PICK_LAYOUT_FOCUS=0
PICK_FAV_LABEL=()
PICK_FAV_BASE=()
PICK_FAV_ON=()
PICK_PAGE_CURSOR=()
PICK_PAGE_OFFSET=()
PICK_BAR_LEFT=-1
PICK_BAR_RIGHT=-1
PICK_SUBMIT_GROUP=-1
PICK_AT=0
PICK_CONFIRMING=0
PICK_CONFIRM_AT=0
PICK_CONFIRM_OFFSET=0
PICK_CONFIRM_COLS=
PICK_CONFIRM_LINE=()
PICK_CONFIRM_STYLE=()
PICK_CONFIRM_SPANS=()
PICK_DEP_ROWS=()
PICK_DEP_HIDDEN=()
PICK_TREE_PREFIX=()
PICK_ON=()
PICK_MISSING=()
PICK_WITHDRAWN=()
PICK_NEXT=
PICK_LABEL_CELLS=0
PICK_VALUE_CELLS=0
PICK_VALUE_COLUMN=0
PICK_CELL_COUNT=0
PICK_CELL_CELLS=()
PICK_CELL_COLUMNS=()
PICK_SPLIT_CELLS=()
PICK_FITTED=
PICK_FITTED_CELLS=
PICK_HEADED=0
PICK_SHOWN=()
PICK_STUCK=()
PICK_EDITS=0
PICK_EDIT_FIRST=0
PICK_ALONE=0
PICK_KEY_ROWS=()
PICK_KEPT_ROW=()
PICK_KEPT_TEXT=()
PICK_KEY=()
PICK_HELD=()
PICK_HELD_AS=()
PICK_OWN=()
PICK_CLASH=()
PICK_CAPTURE=
PICK_NO_WINDOW=0
PICK_CAPTURE_PID=
PICK_CAPTURE_DIR=
PICK_SEP_ANCHOR=()
PICK_FOCUS_ROW=()
PICK_DKIND=()
PICK_DREF=()
PICK_DGROUP=()
PICK_STICKY=()
PICK_HINT=()
PICK_TROWS=24
PICK_TCOLS=80
PICK_CLEAR=0
PICK_CIVIS=0
PICK_UP=
PICK_ED=
PICK_HOME=
PICK_TOP=
PICK_SCREEN=0
PICK_SCREEN_LEAVE=
PICK_SCREEN_STTY=
PICK_SCREEN_HELD=
PICK_SCREEN_TRAPS=
PICK_SCREEN_EXIT=
PICK_CLIPPED=
PICK_WIDTH=0
PICK_ELLIPSIS=
PICK_ARROW=
PICK_TREE_BRANCH=
PICK_TREE_LAST=
PICK_TREE_PIPE=
PICK_TREE_SPACE=
PICK_BOX_H=
PICK_BOX_V=
PICK_BOX_TL=
PICK_BOX_TR=
PICK_BOX_BL=
PICK_BOX_BR=
PICK_HEAVY_H=
PICK_HEAVY_V=
PICK_HEAVY_TL=
PICK_HEAVY_TR=
PICK_HEAVY_BL=
PICK_HEAVY_BR=
PICK_RULE=
PICK_WRAPPED=()
PICK_WRAPPED_SPANS=()
PICK_NOTES=
PICK_LINE=
PICK_EL=
PICK_PREV_COUNT=0
PICK_PREV_ROWS=
PICK_PREV_COLS=
PICK_FRAME=()
PICK_FRAME_STYLE=()
PICK_FRAME_SPANS=()
PICK_FRAME_LEFT=()
PICK_FRAME_RIGHT=()
PICK_FRAME_WIDTH=()
PICK_ROW=
PICK_ROW_STYLE=
PICK_ROW_SPANS=
PICK_TITLE=
PICK_STYLE_TITLE=
PICK_STYLE_PLAIN=
PICK_STYLE_GROUP=
PICK_STYLE_TAB=
PICK_STYLE_ACTIVE=
PICK_STYLE_CHANGED=
PICK_STYLE_FOCUS=
PICK_STYLE_MUTED=
PICK_STYLE_WARNING=
PICK_STYLE_ERROR=
PICK_STYLE_RESET=
PICK_SAVED_TRAPS=
PICK_SAVED_STTY=
PICK_TRAPS_ARMED=0
PICK_SNAP_DIRECT=()
PICK_SNAP_STATE=()
PICK_SNAP_AUTO=()
PICK_GOT_SIGNAL=
PICK_QUIET=0
PICK_DEPNAMES=
PICK_GTOT=0
PICK_GSEL=0
PICK_GTOTS=()
PICK_GSELS=()
PICK_JUMP_DEPTH=1
PICK_REFGROUP=-1
PICK_KEYS_UP=(Up k)
PICK_KEYS_DOWN=(Down j)
PICK_KEYS_PREV_GROUP=(PgUp)
PICK_KEYS_NEXT_GROUP=(PgDn)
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
PICK_KEYS_SEARCH=('/')
PICK_KEYS_FAVORITE=(f)
PICK_BOUND_KEYS=()
PICK_BOUND_ACTIONS=()
PICK_KEY_HELP=()
PICK_KEY_ACTION=
PICK_PRESSED=

# Development entry: load the feature modules in the caller shell.
# The modules hold function definitions only, so dynamic-scope behavior
# matches the previous single file. An ordinary checkout runs demo and
# examples from this file with no build step; releases distribute these
# same sources as one generated bash-prompts.sh.
_BASH_PROMPTS_DIR=$(CDPATH= cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P) || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/core.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/groups.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/layouts.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/search.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/selection.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/choices.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/confirm.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/keybinding.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/capture.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/terminal.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/screen.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/keys.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/render.sh" || return 1
source "$_BASH_PROMPTS_DIR/bash-prompts/interact.sh" || return 1
unset _BASH_PROMPTS_DIR
