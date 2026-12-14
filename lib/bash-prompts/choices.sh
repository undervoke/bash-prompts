# bash-prompts: value rows, the values their prerequisites leave, changes, and columns.
# Function definitions only; sourced in the caller shell by lib/bash-prompts.sh.

pick_csv_has() {
    # $1 = value, $2 = CSV. The local keeps a caller's pick_split_csv result.
    # A value the text does not contain is no token of it, which spares the
    # split on most calls.
    [[ $2 == *"$1"* ]] || return 1
    local -a PICK_SPLIT
    local k
    pick_split_csv "$2"
    for ((k=0; k<${#PICK_SPLIT[@]}; k++)); do
        [[ ${PICK_SPLIT[k]} != "$1" ]] || return 0
    done
    return 1
}

pick_prepare_choices() {
    # Fills unset current and picked values and resolves prerequisites to
    # row indices once, because every change settles all rows again.
    local i j k value
    PICK_DEP_ROWS=()
    PICK_DEP_HIDDEN=()
    PICK_EDITS=0
    PICK_KEY_ROWS=()
    PICK_KEPT_ROW=()
    PICK_KEPT_TEXT=()
    PICK_HELD_AS=()
    PICK_CLASH=()
    PICK_CLASH_KEY=()
    PICK_CELL_COUNT=0
    for ((i=0; i<${#PICK_LABEL[@]}; i++)); do
        PICK_DEP_ROWS[i]=
        [[ ${PICK_VALID[i]:-1} != 0 ]] || continue
        pick_split_csv "${PICK_VALUES[i]-}"
        [[ -n ${PICK_CURRENT[i]+set} ]] || PICK_CURRENT[i]=${PICK_SPLIT[0]-}
        [[ -n ${PICK_CHOICE[i]+set} ]] || PICK_CHOICE[i]=${PICK_CURRENT[i]}
        if [[ -n ${PICK_EDIT[i]-} ]]; then
            PICK_EDITS=1
            pick_keep "$i" "${PICK_CURRENT[i]}"
            pick_keep "$i" "${PICK_CHOICE[i]}"
        else
            for value in "${PICK_CURRENT[i]}" "${PICK_CHOICE[i]}"; do
                if ! pick_csv_has "$value" "${PICK_VALUES[i]}"; then
                    pick_err "'${PICK_LABEL[i]}' has no value '$value'"
                    return 1
                fi
            done
        fi
        if [[ ${PICK_EDIT[i]-} == pick_keybinding || -n ${PICK_KEYBINDING_DEFAULT[i]-} ]]; then
            PICK_KEY_ROWS[${#PICK_KEY_ROWS[@]}]=$i
        fi
        if [[ -n ${PICK_CELLS[i]-} ]]; then
            pick_split_cells "${PICK_CELLS[i]}"
            ((${#PICK_SPLIT_CELLS[@]} <= PICK_CELL_COUNT)) || PICK_CELL_COUNT=${#PICK_SPLIT_CELLS[@]}
        fi
        pick_split_csv "${PICK_DEPS[i]-}"
        for ((k=0; k<${#PICK_SPLIT[@]}; k++)); do
            pick_find_id_into "${PICK_SPLIT[k]}" j
            if ((j < 0)); then
                pick_err "'${PICK_LABEL[i]}' requires unknown '${PICK_SPLIT[k]}'"
                return 1
            fi
            if ((j >= i)); then
                pick_err "'${PICK_LABEL[i]}' requires '${PICK_SPLIT[k]}', which is not ordered before it"
                return 1
            fi
            [[ ${PICK_VALID[j]:-1} == 0 ]] || PICK_DEP_ROWS[i]="${PICK_DEP_ROWS[i]} $j"
        done
    done
    pick_settle
    pick_on_change
}

pick_settle() {
    # Sets PICK_RESULT to the values in effect. Rows follow their
    # prerequisites, so one pass is enough. PICK_CHOICE keeps what was
    # picked, so a row returns to it when its prerequisites do.
    local i j value current off parked IFS=' '
    PICK_SHOWN=()
    PICK_STUCK=()
    for ((i=0; i<${#PICK_LABEL[@]}; i++)); do
        PICK_RESULT[i]=; PICK_ON[i]=1; PICK_MISSING[i]=; PICK_WITHDRAWN[i]=0; PICK_DEP_HIDDEN[i]=0
        [[ ${PICK_VALID[i]:-1} != 0 ]] || continue
        if [[ $PICK_DEPS_HIDE == 1 ]]; then
            for j in ${PICK_DEP_ROWS[i]}; do
                [[ ${PICK_ON[j]} == 0 || ${PICK_DEP_HIDDEN[j]} == 1 ]] || continue
                PICK_DEP_HIDDEN[i]=1
                break
            done
        fi
        value=${PICK_CHOICE[i]}
        current=${PICK_CURRENT[i]}
        off=${PICK_OFF[i]-}
        parked=${PICK_WHILE_OFF[i]-}
        if [[ -z ${PICK_DISABLED[i]:-} ]] && pick_focusable "$i"; then
            for j in ${PICK_DEP_ROWS[i]}; do
                [[ ${PICK_ON[j]} == 0 || ${PICK_DEP_HIDDEN[j]} == 1 ]] || continue
                PICK_MISSING[i]="${PICK_MISSING[i]} $j"
                pick_csv_has "${PICK_CURRENT[j]}" "${PICK_OFF[j]-}" || PICK_WITHDRAWN[i]=1
            done
        fi
        # A picked PICK_WHILE_OFF value ends when the prerequisites are on.
        if [[ -n $parked && -z ${PICK_DISABLED[i]:-} && $value == "$parked" ]] &&
            pick_focusable "$i" && ! pick_while_off "$i"; then
            pick_split_csv "${PICK_VALUES[i]}"
            value=${PICK_SPLIT[0]}
        fi
        # A prerequisite that was already off keeps the row where it started;
        # one that is being turned off takes the row with it.
        if pick_while_off "$i"; then
            pick_csv_has "$value" "$off" || value=$parked
        elif [[ -n ${PICK_MISSING[i]} ]] && ! pick_csv_has "$value" "$off"; then
            if [[ ${PICK_WITHDRAWN[i]} == 0 ]] || pick_csv_has "$current" "$off"; then
                value=$current
            else
                pick_split_csv "$off"
                value=${PICK_SPLIT[0]-$value}
            fi
        fi
        PICK_RESULT[i]=$value
        ! pick_csv_has "$value" "$off" || PICK_ON[i]=0
    done
    if ((${#PICK_KEY_ROWS[@]})); then pick_find_clashes; fi
    [[ -z ${PICK_SETTLED-} ]] || PICK_SETTLED=$(pick_settle_state)
}

pick_settle_state() {
    # Prints what pick_settle reads and writes. While it prints the same, a
    # settle would change nothing.
    declare -p PICK_LABEL PICK_VALID PICK_HIDDEN PICK_DEPS_HIDE PICK_DEP_HIDDEN PICK_CHOICE PICK_CURRENT PICK_OFF PICK_WHILE_OFF \
        PICK_VALUES PICK_DISABLED PICK_FOCUSABLE PICK_DEP_ROWS PICK_KEY_ROWS PICK_KEYBINDING_SCOPE \
        PICK_RESULT PICK_ON PICK_MISSING PICK_WITHDRAWN PICK_SHOWN PICK_STUCK \
        PICK_CLASH PICK_CLASH_KEY PICK_HELD PICK_HELD_AS PICK_OWN 2>/dev/null || :
}

pick_while_off() {
    [[ -n ${PICK_WHILE_OFF[$1]-} && -n ${PICK_MISSING[$1]} &&
        ( ${PICK_WITHDRAWN[$1]} == 1 || ${PICK_CURRENT[$1]} == "${PICK_WHILE_OFF[$1]}" ) ]]
}

pick_value_allowed() {
    # $1 = row, $2 = value. A row whose prerequisite is off can only stay
    # where it started or turn off.
    if [[ -n ${PICK_WHILE_OFF[$1]-} && $2 == "${PICK_WHILE_OFF[$1]}" ]]; then
        pick_while_off "$1"
        return $?
    fi
    [[ -n ${PICK_MISSING[$1]} ]] || return 0
    pick_csv_has "$2" "${PICK_OFF[$1]-}" && return 0
    ! pick_while_off "$1" || return 1
    [[ ${PICK_WITHDRAWN[$1]} == 0 && $2 == "${PICK_CURRENT[$1]}" ]]
}

pick_keep() {
    # $1 = edit row, $2 = text; keeps it among the row's values, after the
    # fixed ones. A key row keeps only what could be entered.
    local k
    ! pick_csv_has "$2" "${PICK_VALUES[$1]-}" || return 0
    if [[ ${PICK_EDIT[$1]} == pick_keybinding ]]; then
        pick_keybinding_holds "$1" "$2" || return 0
    fi
    for ((k=0; k<${#PICK_KEPT_ROW[@]}; k++)); do
        [[ ${PICK_KEPT_ROW[k]} != "$1" || ${PICK_KEPT_TEXT[k]} != "$2" ]] || return 0
    done
    PICK_KEPT_ROW[k]=$1
    PICK_KEPT_TEXT[k]=$2
}

pick_row_values() {
    # $1 = row; fills PICK_SPLIT with the values it moves through.
    local k
    pick_split_csv "${PICK_VALUES[$1]-}"
    [[ -n ${PICK_EDIT[$1]-} ]] || return 0
    for ((k=0; k<${#PICK_KEPT_ROW[@]}; k++)); do
        [[ ${PICK_KEPT_ROW[k]} != "$1" ]] || PICK_SPLIT[${#PICK_SPLIT[@]}]=${PICK_KEPT_TEXT[k]}
    done
}

pick_next_allowed() {
    # $1 = row, $2 = -1 to go backwards; sets PICK_NEXT to the value after
    # the one in effect, or to nothing when the row has no other to take.
    local idx=$1 dir=${2:-1} k n at=-1 to
    PICK_NEXT=
    pick_row_values "$idx"
    n=${#PICK_SPLIT[@]}
    for ((k=0; k<n; k++)); do
        [[ ${PICK_SPLIT[k]} != "${PICK_RESULT[idx]}" ]] || at=$k
    done
    for ((k=1; k<n + (at < 0); k++)); do
        if ((at >= 0)); then to=$(((at + dir * k + n * k) % n))
        elif ((dir > 0)); then to=$((k - 1))
        else to=$((n - k)); fi
        pick_value_allowed "$idx" "${PICK_SPLIT[to]}" || continue
        PICK_NEXT=${PICK_SPLIT[to]}
        return 0
    done
    return 1
}

pick_missing_names() {
    # $1 = row; sets PICK_DEPNAMES to the prerequisites that are off.
    pick_row_names "$1" "${PICK_MISSING[$1]-}"
}

pick_row_names() {
    # $1 = row, $2 = other rows; sets PICK_DEPNAMES to the labels of the
    # others, with the entry path of those shown on another page.
    local j page here=${PICK_ITEM_PAGE[$1]:-0} IFS=' '
    PICK_DEPNAMES=
    for j in $2; do
        PICK_DEPNAMES="${PICK_DEPNAMES:+$PICK_DEPNAMES, }${PICK_LABEL[j]}"
        page=${PICK_ITEM_PAGE[j]:-0}
        ((page == here)) || PICK_DEPNAMES="$PICK_DEPNAMES (${PICK_PAGE_NAME[page]})"
    done
}

pick_change_value() {
    # Toggle: without an Edit key it edits a row that can be edited.
    local idx=${PICK_FOCUS[PICK_CURSOR]}
    if [[ -n ${PICK_LINK[idx]-} ]]; then pick_follow_link "$idx"
    elif [[ -n ${PICK_EDIT[idx]-} ]] && ((${#PICK_KEYS_EDIT[@]} == 0)); then pick_edit_value "$idx"
    else pick_next_value; fi
}

pick_edit_row() {
    local idx=${PICK_FOCUS[PICK_CURSOR]}
    if [[ -n ${PICK_LINK[idx]-} ]]; then pick_follow_link "$idx"
    elif [[ -n ${PICK_EDIT[idx]-} ]]; then pick_edit_value "$idx"
    else pick_next_value; fi
}

pick_follow_link() {
    # $1 = row; opens the page of the row its PICK_LINK names and focuses it.
    local j
    pick_find_id_into "${PICK_LINK[$1]}" j
    ((j >= 0)) && [[ ${PICK_HIDDEN[j]-} != 1 && ${PICK_DEP_HIDDEN[j]:-0} != 1 ]] || return 0
    pick_show_page "${PICK_ITEM_PAGE[j]:-0}"
    PICK_LAYOUT_FOCUS=0
    pick_search_cursor "$j"
}

pick_page_action() {
    # Submit acts on the focused row too wherever a submit entry exists, so
    # only that entry submits: on the submit page it runs the focused
    # action, and elsewhere it edits the row.
    if ! pick_on_submit_page; then
        if [[ $PICK_KEY_ACTION == submit ]] && ((PICK_SUBMIT_GROUP >= 0 && !PICK_LAYOUT_FOCUS)) && ! pick_at_side_submit; then
            PICK_KEY_ACTION=edit
        fi
        return 0
    fi
    case $PICK_KEY_ACTION in
        toggle|edit|submit)
            PICK_SUBMIT_CHOSEN=$PICK_CURSOR
            if pick_submit_action "$PICK_CURSOR"; then PICK_KEY_ACTION=submit
            else PICK_KEY_ACTION=cancel; fi
            ;;
        prev_value|next_value) PICK_KEY_ACTION= ;;
    esac
}

pick_next_value() {
    # $1 = -1 to go backwards.
    local idx=${PICK_FOCUS[PICK_CURSOR]}
    PICK_MSG=
    if ! pick_focusable "$idx" || [[ -n ${PICK_LINK[idx]-} ]]; then return 0; fi
    if [[ -n ${PICK_DISABLED[idx]:-} ]]; then pick_message "$PICK_STYLE_ERROR" "${PICK_DISABLED[idx]}"; return 0; fi
    if ! pick_next_allowed "$idx" "${1-}"; then
        pick_missing_names "$idx"
        [[ -z $PICK_DEPNAMES ]] || pick_message "$PICK_STYLE_ERROR" "${PICK_LABEL[idx]} requires $PICK_DEPNAMES."
        return 0
    fi
    pick_take_value "$idx" "$PICK_NEXT"
}

pick_edit_value() {
    # $1 = row; runs its edit function, which reads and sets PICK_VALUE.
    local idx=$1 PICK_VALUE
    PICK_MSG=
    if ! pick_focusable "$idx"; then return 0; fi
    if [[ -n ${PICK_DISABLED[idx]:-} ]]; then pick_message "$PICK_STYLE_ERROR" "${PICK_DISABLED[idx]}"; return 0; fi
    if [[ -n ${PICK_MISSING[idx]} ]]; then
        pick_missing_names "$idx"
        pick_message "$PICK_STYLE_ERROR" "${PICK_LABEL[idx]} requires $PICK_DEPNAMES."
        return 0
    fi
    PICK_VALUE=${PICK_RESULT[idx]}
    "${PICK_EDIT[idx]}" "$idx" || return 0
    pick_take_value "$idx" "$PICK_VALUE"
}

pick_take_value() {
    # $1 = row, $2 = picked value; says what else it changed and whether the
    # key is taken, after any warning already shown.
    local idx=$1 i changed=0 also= notes= hidden="${!PICK_HIDDEN[*]}=${PICK_HIDDEN[*]}/${PICK_DEP_HIDDEN[*]}"
    local -a before=("${PICK_RESULT[@]}")
    PICK_CHOICE[idx]=$2
    PICK_COUNTS_DIRTY=1
    [[ -z ${PICK_EDIT[idx]-} ]] || pick_keep "$idx" "$2"
    pick_settle
    pick_on_change "$idx"
    [[ "${!PICK_HIDDEN[*]}=${PICK_HIDDEN[*]}/${PICK_DEP_HIDDEN[*]}" == "$hidden" ]] || pick_rebuild_rows
    for ((i=0; i<${#PICK_LABEL[@]}; i++)); do
        [[ ${PICK_RESULT[i]} != "${before[i]}" ]] || continue
        changed=1
        [[ $i != "$idx" ]] || continue
        also="${also:+$also, }${PICK_LABEL[i]}"
    done
    if ((changed)); then
        PICK_VALUE_GENERATION=$((PICK_VALUE_GENERATION + 1))
    fi
    [[ -z $also ]] || notes="Also changed $also."
    if [[ -n ${PICK_CLASH[idx]-} ]]; then
        pick_row_names "$idx" "${PICK_CLASH[idx]}"
        notes="${notes:+$notes }Same key as $PICK_DEPNAMES."
    fi
    [[ -z $notes ]] || pick_message "$PICK_STYLE_WARNING" "${PICK_MSG:+$PICK_MSG }$notes"
}

pick_rebuild_rows() {
    # Shows the rows again after PICK_ON_CHANGE hid or showed some, keeping
    # the focus on its row while that stays shown.
    local idx=${PICK_FOCUS[PICK_CURSOR]-} k
    pick_build_rows
    for ((k=0; k<${#PICK_FOCUS[@]}; k++)); do
        [[ ${PICK_FOCUS[k]} != "$idx" ]] || { PICK_CURSOR=$k; return 0; }
    done
    PICK_CURSOR=0
    pick_normalize_cursor
}

pick_on_change() {
    # $1 = row that took a value, or none before the first draw. Runs
    # PICK_ON_CHANGE, which may set the choices, label styles, and hidden
    # flags of rows; an edit row keeps a choice set there as if it had been
    # entered, and the rows settle again unless the state is still the one
    # the last settle, here or in the hook, left.
    local i PICK_SETTLED
    local -a before=()
    [[ -n ${PICK_ON_CHANGE-} ]] || return 0
    for i in "${!PICK_CHOICE[@]}"; do before[i]=${PICK_CHOICE[i]}; done
    PICK_SETTLED=$(pick_settle_state)
    "$PICK_ON_CHANGE" "$@"
    for i in "${!PICK_CHOICE[@]}"; do
        [[ -n ${PICK_EDIT[i]-} && ${PICK_CHOICE[i]} != "${before[i]-}" ]] || continue
        pick_keep "$i" "${PICK_CHOICE[i]}"
    done
    [[ $(pick_settle_state) == "$PICK_SETTLED" ]] || pick_settle
}

pick_refuse_choices() {
    # Whether something keeps the values from being submitted.
    if ((PICK_ALONE)) && [[ -z ${PICK_RESULT[0]} ]]; then
        pick_message "$PICK_STYLE_ERROR" 'No key is entered yet.'
        return 0
    fi
    pick_refuse_clash
}

pick_format_value() {
    # $1 = row, $2 = value; sets PICK_TEXT to how the row shows it.
    local format=${PICK_FORMAT[$1]-}
    [[ -n $format || ${PICK_EDIT[$1]-} != pick_keybinding ]] || format=pick_keybinding_format
    PICK_TEXT=$2
    if [[ -z $2 && -n ${PICK_EDIT[$1]-} ]]; then PICK_TEXT=none
    elif [[ -n $format ]]; then "$format" "$2" "$1"; fi
}

pick_split_cells() {
    # $1 = tab-separated cells; fills PICK_SPLIT_CELLS.
    local rest=$1
    PICK_SPLIT_CELLS=()
    [[ -n $rest ]] || return 0
    while true; do
        PICK_SPLIT_CELLS[${#PICK_SPLIT_CELLS[@]}]=${rest%%$'\t'*}
        [[ $rest == *$'\t'* ]] || break
        rest=${rest#*$'\t'}
    done
}

pick_measure_values() {
    # Widths of the shown rows' labels, cells, and values, so the columns
    # stay put while values change.
    local i k g width text line detail=0
    PICK_LABEL_CELLS=0
    PICK_VALUE_CELLS=0
    PICK_CELL_CELLS=()
    PICK_HEADED=0
    for i in "${PICK_FOCUS[@]}"; do
        ((i < ${#PICK_LABEL[@]})) || continue
        g=${PICK_IGROUP[i]}
        pick_clip "${PICK_TREE_PREFIX[i]-}${PICK_LABEL[i]}" 9999
        width=$((PICK_WIDTH + 2 + 2 * (PICK_GLEVEL[g] - PICK_GLEVEL[PICK_ROOT])))
        ((width <= PICK_LABEL_CELLS)) || PICK_LABEL_CELLS=$width
        # Detail labels start a step inside the label and end two cells before
        # the value, which follows the label column by two.
        text=${PICK_DETAIL[i]-}
        while [[ -n $text ]]; do
            line=${text%%$'\n'*}
            if [[ $line == "$text" ]]; then text=; else text=${text#*$'\n'}; fi
            pick_clip "${line%%$'\t'*}" 9999
            width=$((PICK_WIDTH + 4 + 2 * (PICK_GLEVEL[g] - PICK_GLEVEL[PICK_ROOT])))
            ((width <= detail)) || detail=$width
        done
        if [[ -n ${PICK_CELLS[i]-} ]]; then
            PICK_HEADED=1
            pick_split_cells "${PICK_CELLS[i]}"
            for ((k=0; k<${#PICK_SPLIT_CELLS[@]}; k++)); do
                pick_clip "${PICK_SPLIT_CELLS[k]}" 9999
                ((PICK_WIDTH <= ${PICK_CELL_CELLS[k]:-0})) || PICK_CELL_CELLS[k]=$PICK_WIDTH
            done
        fi
        pick_split_csv "${PICK_VALUES[i]-}"
        if [[ -n ${PICK_EDIT[i]-} ]]; then
            PICK_HEADED=1
            # The widest key is five modifiers with Space; keys are separated by ', '.
            if [[ ${PICK_EDIT[i]} != pick_keybinding ]]; then pick_row_values "$i"
            else
                width=$((13 * ${PICK_KEYBINDING_MAX[i]:-1} - 2))
                ((PICK_VALUE_CELLS >= width)) || PICK_VALUE_CELLS=$width
            fi
        fi
        if pick_value_aligned; then PICK_SPLIT+=("${PICK_RESULT[i]}"); fi
        for ((k=0; k<${#PICK_SPLIT[@]}; k++)); do
            PICK_TEXT=${PICK_SPLIT[k]}
            [[ -z ${PICK_FORMAT[i]-} ]] || pick_format_value "$i" "$PICK_TEXT"
            pick_clip "$PICK_TEXT" 9999
            ((PICK_WIDTH <= PICK_VALUE_CELLS)) || PICK_VALUE_CELLS=$PICK_WIDTH
        done
    done
    pick_page_columns
    if ((${#PICK_HEADS[@]} == 0)); then PICK_HEADED=0; fi
    if ((PICK_HEADED)); then
        pick_clip "${PICK_HEADS[0]-}" 9999
        ((PICK_WIDTH + 2 <= PICK_LABEL_CELLS)) || PICK_LABEL_CELLS=$((PICK_WIDTH + 2))
        for k in "${!PICK_CELL_CELLS[@]}"; do
            pick_clip "${PICK_HEADS[k + 1]-}" 9999
            ((PICK_WIDTH <= PICK_CELL_CELLS[k])) || PICK_CELL_CELLS[k]=$PICK_WIDTH
        done
        pick_clip "${PICK_HEADS[PICK_CELL_COUNT + 1]-}" 9999
        ((PICK_WIDTH <= PICK_VALUE_CELLS)) || PICK_VALUE_CELLS=$PICK_WIDTH
    fi
    # Detail labels may also take the room of the cells.
    for k in "${!PICK_CELL_CELLS[@]}"; do
        ((PICK_CELL_CELLS[k] == 0)) || detail=$((detail - PICK_CELL_CELLS[k] - 2))
    done
    ((detail <= PICK_LABEL_CELLS)) || PICK_LABEL_CELLS=$detail
}

pick_page_columns() {
    # Sets PICK_HEADS to the column headers of the page: the PICK_GROUP_COLUMNS
    # of its group, or of the nearest group above it that has them, or else
    # PICK_COLUMNS.
    local g=$PICK_ROOT
    while ((g > 0)) && [[ -z ${PICK_GROUP_COLUMNS[g - 1]+set} ]]; do g=${PICK_GPARENT[g]}; done
    PICK_HEADS=("${PICK_COLUMNS[@]}")
    ((g > 0)) || return 0
    pick_split_cells "${PICK_GROUP_COLUMNS[g - 1]}"
    PICK_HEADS=("${PICK_SPLIT_CELLS[@]}")
}

pick_value_aligned() {
    case ${PICK_COLUMN_ALIGN[PICK_CELL_COUNT + 1]-} in center|right) return 0 ;; esac
    return 1
}

pick_value_column() {
    # $1 = width; sets PICK_VALUE_COLUMN and PICK_CELL_COLUMNS. Long labels
    # are shortened so the cells and the widest value fit, but never below a
    # third of the width; then cells give way, from the last one.
    local cols=$1 k width rest=$((PICK_VALUE_CELLS + 2)) over
    PICK_VALUE_WIDTH=$PICK_VALUE_CELLS
    PICK_CELL_COLUMNS=()
    for k in "${!PICK_CELL_CELLS[@]}"; do
        PICK_CELL_COLUMNS[k]=${PICK_CELL_CELLS[k]}
        ((PICK_CELL_CELLS[k] == 0)) || rest=$((rest + PICK_CELL_CELLS[k] + 2))
    done
    PICK_VALUE_COLUMN=$PICK_LABEL_CELLS
    ((PICK_VALUE_COLUMN + rest <= cols)) || PICK_VALUE_COLUMN=$((cols - rest))
    ((PICK_VALUE_COLUMN >= cols / 3)) || PICK_VALUE_COLUMN=$((cols / 3))
    ((PICK_VALUE_COLUMN <= PICK_LABEL_CELLS)) || PICK_VALUE_COLUMN=$PICK_LABEL_CELLS
    over=$((PICK_VALUE_COLUMN + rest - cols))
    for ((k=PICK_CELL_COUNT-1; k>=0 && over>0; k--)); do
        width=${PICK_CELL_COLUMNS[k]:-0}
        ((width)) || continue
        if ((width - over >= 4)); then
            PICK_CELL_COLUMNS[k]=$((width - over))
            over=0
        else
            PICK_CELL_COLUMNS[k]=0
            over=$((over - width - 2))
        fi
    done
    # The label takes back what a dropped cell left over.
    if ((over < 0)); then
        PICK_VALUE_COLUMN=$((PICK_VALUE_COLUMN - over))
        ((PICK_VALUE_COLUMN <= PICK_LABEL_CELLS)) || PICK_VALUE_COLUMN=$PICK_LABEL_CELLS
    fi
    if ((over > 0)); then
        PICK_VALUE_WIDTH=$((PICK_VALUE_CELLS - over))
        ((PICK_VALUE_WIDTH > 0)) || PICK_VALUE_WIDTH=0
    fi
}

pick_fit() {
    # $1 = text, $2 = cells; sets PICK_FITTED to the text, shortened if it is
    # too wide, aligned by $3, with two spaces after the column. START and
    # END mark the fitted text within it for styling.
    local text=$1 cells pad before=0 free lead=
    pick_clip "$text" "$2"
    cells=$PICK_WIDTH
    if [[ $PICK_CLIPPED != "$text" ]]; then
        pick_clip "$text" "$(($2 - ${#PICK_ELLIPSIS}))"
        text=$PICK_CLIPPED$PICK_ELLIPSIS
        cells=$((PICK_WIDTH + ${#PICK_ELLIPSIS}))
    fi
    free=$(($2 - cells))
    if ((free > 0)); then
        case ${3-} in center) before=$((free / 2)) ;; right) before=$free ;; esac
    fi
    printf -v lead '%*s' "$before" ''
    printf -v pad '%*s' "$((free - before + 2))" ''
    PICK_FITTED_START=$before
    PICK_FITTED_END=$((before + ${#text}))
    PICK_FITTED=$lead$text$pad
}

pick_fit_cells() {
    # Sets PICK_FITTED_CELLS to the cells in PICK_SPLIT_CELLS, each in its
    # column.
    local k
    PICK_FITTED_CELLS=
    for k in "${!PICK_CELL_COLUMNS[@]}"; do
        ((PICK_CELL_COLUMNS[k])) || continue
        pick_fit "${PICK_SPLIT_CELLS[k]-}" "${PICK_CELL_COLUMNS[k]}" "${PICK_COLUMN_ALIGN[k + 1]-}"
        PICK_FITTED_CELLS+=$PICK_FITTED
    done
}

pick_column_line() {
    # Sets PICK_ROW to the column headers.
    pick_fit "${PICK_HEADS[0]-}" "$((PICK_VALUE_COLUMN - 2))"
    PICK_ROW="  $PICK_FITTED"
    PICK_SPLIT_CELLS=("${PICK_HEADS[@]:1:PICK_CELL_COUNT}")
    pick_fit_cells
    PICK_ROW+=$PICK_FITTED_CELLS
    if ! pick_value_aligned; then PICK_ROW+=${PICK_HEADS[PICK_CELL_COUNT + 1]-}
    elif ((PICK_VALUE_WIDTH)); then
        pick_fit "${PICK_HEADS[PICK_CELL_COUNT + 1]-}" "$PICK_VALUE_WIDTH" "${PICK_COLUMN_ALIGN[PICK_CELL_COUNT + 1]}"
        PICK_ROW+=${PICK_FITTED%  }
    fi
}

pick_value_spans() {
    # $1 = row, $2 and $3 = where its value starts and ends in PICK_ROW, $4 =
    # its role. Sets PICK_VALUE_SPANS, with the parts PICK_VALUE_ERROR names
    # in the error role.
    local at=$2 end=$3 role=$4 marked=" ${PICK_VALUE_ERROR[$1]-} " k last= now
    PICK_VALUE_SPANS="$at $role"
    [[ -n ${marked// /} ]] || return 0
    PICK_VALUE_SPANS=
    pick_value_parts "$1"
    for k in "${!PICK_PART_CHARS[@]}"; do
        now=$((at + PICK_PART_CHARS[k]))
        ((now < end)) || break
        if [[ $marked == *" $k "* ]]; then
            [[ $last == ERROR ]] || PICK_VALUE_SPANS+=" $now ERROR"
            last=ERROR
        elif [[ $last != "$role" ]]; then
            PICK_VALUE_SPANS+=" $now $role"
            last=$role
        fi
        # The separator after a marked part keeps the value's role.
        [[ $last == ERROR && -n ${PICK_PART_CHARS[k + 1]-} ]] || continue
        now=$((at + PICK_PART_CHARS[k + 1] - 2))
        ((now < end)) || break
        PICK_VALUE_SPANS+=" $now $role"
        last=$role
    done
}

pick_value_line() {
    # $1 = row, $2 = focus position, $3 = indent. Also sets PICK_NOTES.
    local idx=$1 notes=${PICK_NOTE[$1]-} role=PLAIN lead="$3  " base=PLAIN tone= spans=
    # Neither changes until a value does.
    if [[ -z ${PICK_SHOWN[idx]+set} ]]; then
        pick_format_value "$idx" "${PICK_RESULT[idx]}"
        PICK_SHOWN[idx]=$PICK_TEXT
        PICK_STUCK[idx]=0
        if [[ -n ${PICK_DISABLED[idx]:-} ]]; then PICK_STUCK[idx]=1
        elif [[ -z ${PICK_EDIT[idx]-} || -n ${PICK_MISSING[idx]} ]] && ! pick_next_allowed "$idx"; then PICK_STUCK[idx]=1; fi
    fi
    if [[ -n ${PICK_MISSING[idx]} ]]; then
        pick_missing_names "$idx"
        notes="${notes:+$notes; }requires $PICK_DEPNAMES"
    fi
    [[ -z ${PICK_DISABLED[idx]:-} ]] || notes="${notes:+$notes; }${PICK_DISABLED[idx]}"
    PICK_ROW_STYLE=
    if ((PICK_STUCK[idx])); then
        PICK_ROW_STYLE=$PICK_STYLE_MUTED
        role=MUTED
        base=MUTED
    fi
    if (($2 == PICK_AT)); then
        lead="$3> "
        PICK_ROW_STYLE=$PICK_STYLE_FOCUS
        base=FOCUS
    fi
    case ${PICK_LABEL_STYLE[idx]-} in
        strong) tone=FOCUS ;;
        warning) tone=WARNING ;;
        error) tone=ERROR ;;
        muted) tone=MUTED ;;
    esac
    # A focused label keeps the focus bold under its tone.
    [[ -z $tone || $base != FOCUS ]] || tone=FOCUS+$tone
    [[ ${PICK_RESULT[idx]} == "${PICK_CURRENT[idx]}" ]] || role=CHANGED
    if [[ -n ${PICK_CLASH[idx]-} ]]; then
        role=ERROR
        pick_row_names "$idx" "${PICK_CLASH[idx]}"
        notes="same key as $PICK_DEPNAMES${notes:+; $notes}"
    fi
    local tree=${PICK_TREE_PREFIX[idx]-} start
    pick_fit "$tree${PICK_LABEL[idx]}" "$((PICK_VALUE_COLUMN - ${#lead}))"
    PICK_ROW=$lead$PICK_FITTED
    start=$((${#lead} + ${#tree}))
    ((start <= ${#PICK_ROW})) || start=${#PICK_ROW}
    # The tree is dim on a plain row; the label's own style gives way to the
    # row's after it.
    if [[ -n $tree && $base == PLAIN ]]; then
        spans="${#lead} MUTED $start ${tone:-$base} "
        [[ -z $tone ]] || spans+="${#PICK_ROW} $base "
    elif [[ -n $tone ]]; then
        spans="$start $tone ${#PICK_ROW} $base "
    fi
    if ((${#PICK_CELL_COLUMNS[@]})); then
        pick_split_cells "${PICK_CELLS[idx]-}"
        pick_fit_cells
        PICK_ROW+=$PICK_FITTED_CELLS
    fi
    if pick_value_aligned && ((PICK_VALUE_WIDTH)); then
        pick_fit "${PICK_SHOWN[idx]}" "$PICK_VALUE_WIDTH" "${PICK_COLUMN_ALIGN[PICK_CELL_COUNT + 1]}"
        pick_value_spans "$idx" "$((${#PICK_ROW} + PICK_FITTED_START))" "$((${#PICK_ROW} + PICK_FITTED_END))" "$role"
        PICK_ROW_SPANS="$spans$PICK_VALUE_SPANS $((${#PICK_ROW} + PICK_FITTED_END)) MUTED"
        PICK_ROW+=${PICK_FITTED%  }
        PICK_ROW+="${notes:+  $notes}"
        PICK_NOTES=$notes
        return 0
    fi
    pick_value_spans "$idx" "${#PICK_ROW}" "$((${#PICK_ROW} + ${#PICK_SHOWN[idx]}))" "$role"
    PICK_ROW_SPANS="$spans$PICK_VALUE_SPANS"
    PICK_ROW=$PICK_ROW${PICK_SHOWN[idx]}
    PICK_ROW_SPANS="$PICK_ROW_SPANS ${#PICK_ROW} MUTED"
    PICK_ROW="$PICK_ROW${notes:+  $notes}"
    PICK_NOTES=$notes
}
