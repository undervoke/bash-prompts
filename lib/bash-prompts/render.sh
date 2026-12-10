# bash-prompts: viewport layout, sticky headers, rows, and frame composition.
# Function definitions only; sourced in the caller shell by lib/bash-prompts.sh.

pick_sticky() {
    # Keep the nearest ancestors when a short viewport cannot fit them all;
    # the caller reserves one row for the focused item.
    local capacity=$1 g=${PICK_DGROUP[PICK_OFFSET]:-0} i keep
    local -a reverse=()
    PICK_STICKY=()
    while ((g > 0 && g != PICK_ROOT)); do
        if [[ -n ${PICK_GLABEL[g]} ]] && ((PICK_GROW[g] < PICK_OFFSET)); then
            reverse[${#reverse[@]}]=$g
        fi
        g=${PICK_GPARENT[g]}
    done
    keep=${#reverse[@]}
    ((keep <= capacity)) || keep=$capacity
    for ((i=keep-1; i>=0; i--)); do PICK_STICKY[${#PICK_STICKY[@]}]=${reverse[i]}; done
    return 0
}

pick_frame_row() {
    # $1 = text, $2 = style, $3 = spans: pairs of an offset and the role
    # whose PICK_STYLE_* applies from there. Writes at the frame cursor.
    local n=$frame_at
    PICK_FRAME[n]=$1
    PICK_FRAME_STYLE[n]=${2-}
    PICK_FRAME_SPANS[n]=${3-}
    frame_at=$((n + 1))
}

pick_plan_width() {
    # $1 = outer width. Partitions it from the outside in, and sets inner
    # to the width left for page rows. A framed level resets bar indentation.
    local width=$1 k pad=0 framed=0 panel
    outer=0
    for ((k=0; k<depth; k++)); do
        layout_width[k]=$width
        case ${layout_mode[k]} in
            tabs) width=$((width - 4)); pad=0; framed=1 ;;
            side)
                panel=$width
                if ((k == 0)) && [[ ${PICK_LEFTTABS_FRAME:-0} == 1 ]]; then outer=1; panel=$((width - 4)); fi
                ((panel >= 40)) || return 1
                pick_side_list "$k" "$panel"
                width=$((panel - layout_cells[k] - 4))
                pad=0; framed=1
                ;;
            bar) layout_indent[k]=$pad; pad=$((pad + 2)) ;;
        esac
    done
    inner=$width
    # Keep the historical geometry for up to two bars of folder tabs with
    # an optional side panel at the end. New shapes reserve a usable page.
    ((!extended || !framed || inner >= 12))
}

pick_plan_height() {
    # $1 = height, $2 = outer width. Reserves bars, title, messages, hints,
    # columns and spacers before deciding if the frames fit around the list.
    local rows=$1 cols=$2 k extra=0 capacity room reserve=0
    [[ $PICK_MODE != choices ]] || pick_value_column "$inner"
    PICK_WRAPPED=()
    msg_style=$PICK_MSG_STYLE
    if [[ -n $PICK_MSG ]]; then pick_wrap "$PICK_MSG" "$cols"
    elif [[ $PICK_MODE == choices && -z $PICK_FIELD ]] && ((PICK_AT >= 0)); then
        # Show the focused row's note if it was clipped at this width.
        msg_style=$PICK_STYLE_MUTED
        pick_item_line "${PICK_FOCUS[PICK_CURSOR]}" "$PICK_CURSOR"
        pick_clip "$PICK_ROW" "$inner"
        [[ $PICK_CLIPPED == "$PICK_ROW" ]] || pick_wrap "$PICK_NOTES" "$cols"
    fi
    [[ -z $PICK_FIELD ]] || PICK_WRAPPED=("$PICK_FIELD" "${PICK_WRAPPED[@]}")

    avail=$((rows - 1)) # Keep one row for the focused item.
    show_title=0; show_columns=0; tab_spacer=0; spacer=0; msg_spacer=0
    for ((k=0; k<depth; k++)); do
        layout_head[k]=0
        if [[ ${layout_mode[k]} == side ]]; then
            layout_head[k]=1
            extra=$((extra + 2))
        elif ((avail > 0)); then
            layout_head[k]=1
            avail=$((avail - 1))
            # A folder's label row is already reserved; add its other borders.
            if [[ ${layout_mode[k]} == tabs ]]; then layout_head[k]=3; extra=$((extra + 3)); fi
        elif [[ ${layout_mode[k]} == tabs ]]; then return 1; fi
    done
    search_rows=0
    if ((search_boxes)); then
        room=$((avail - extra - outer))
        if ((room >= 3 * search_boxes)); then search_rows=3
        elif ((room >= search_boxes)); then search_rows=1; fi
        avail=$((avail - search_rows * search_boxes))
    fi
    if ((review)); then
        # Give the preview and actions space before optional page furniture.
        avail=$((avail - extra - outer))
        ((avail >= 0)) || return 1
        reserve=$((bare ? 1 : ${#PICK_FOCUS[@]} + 1))
        ((avail >= reserve)) || reserve=$avail
        avail=$((avail - reserve))
    fi
    menu=$menu_rows
    ((menu <= avail)) || menu=$avail
    avail=$((avail - menu))
    if ((avail > 0)); then show_title=1; avail=$((avail - 1)); fi
    msg_rows=${#PICK_WRAPPED[@]}
    ((msg_rows <= avail)) || msg_rows=$avail
    avail=$((avail - msg_rows))
    hint_rows=${#PICK_HINT[@]}
    ((hint_rows <= avail)) || hint_rows=$avail
    avail=$((avail - hint_rows))
    if [[ $PICK_MODE == choices ]] && ((PICK_HEADED && avail > 0 && PICK_SEARCH_EMPTY < 0 && !review)); then show_columns=1; avail=$((avail - 1)); fi
    if ((avail > 0)); then spacer=1; avail=$((avail - 1)); fi
    if ((msg_rows > 0 && avail > 0)); then msg_spacer=1; avail=$((avail - 1)); fi

    # The root side frame uses the reserved title row and adds a bottom row.
    if ((review)); then avail=$((avail + reserve))
    else avail=$((avail - extra - outer)); fi
    ((avail >= 0)) || return 1
    if ((depth && avail > reserve)) && [[ ${layout_mode[depth - 1]} == bar ]]; then
        tab_spacer=1; avail=$((avail - 1))
    fi
    capacity=$((avail + 1 + show_columns + tab_spacer))
    if [[ -n ${PICK_SEARCH_BOX[page_box]-} ]]; then capacity=$((capacity + search_rows)); fi
    for ((k=depth - 1; k>=0; k--)); do
        case ${layout_mode[k]} in
            side)
                ((show_title && capacity >= 3)) || return 1
                layout_room[k]=$capacity
                capacity=$((capacity + 2))
                ;;
            tabs) capacity=$((capacity + 4)) ;;
            bar) capacity=$((capacity + layout_head[k])) ;;
        esac
        if [[ -n ${PICK_SEARCH_BOX[${PICK_PATH[k]}]-} ]]; then capacity=$((capacity + search_rows)); fi
    done
}

pick_plan_frame() {
    # $1 = height, $2 = outer width. Degrades inner side panels first, then
    # all folder tabs together. Reserves prefix slots for inside-out wrapping.
    local k seen=0 extended=0
    for ((k=0; k<depth; k++)); do
        layout_mode[k]=${PICK_LAYOUT_KIND[${PICK_PATH[k]}]}
        if ((PICK_SEARCH_EMPTY == 0 && k == 0 && !bare)); then layout_mode[k]=bar; fi
        if [[ ${layout_mode[k]} == tabs ]]; then
            layout_light[k]=$((seen > 0))
            seen=$((seen + 1))
            if ((seen > 2)); then extended=1; fi
        elif ((k < depth - 1)); then extended=1; fi
    done
    while :; do
        if pick_plan_width "$2" && pick_plan_height "$1" "$2"; then break; fi
        for ((k=depth - 1; k>=0; k--)); do
            [[ ${layout_mode[k]} == side ]] || continue
            layout_mode[k]=bar
            break
        done
        ((k < 0)) || continue
        for ((k=0; k<depth; k++)); do layout_mode[k]=bar; done
    done
    frame_at=$show_title
    for ((k=0; k<depth; k++)); do
        if [[ -n ${PICK_SEARCH_BOX[${PICK_PATH[k]}]-} ]]; then frame_at=$((frame_at + search_rows)); fi
        layout_top[k]=$frame_at
        frame_at=$((frame_at + layout_head[k]))
    done
}

pick_count_search_boxes() {
    # Counts the search boxes on the path, and the page's unless it is hidden.
    local k
    search_boxes=0
    if ((PICK_SEARCH_ENABLED && (!bare || folded))) && ! pick_on_submit_page; then
        for ((k=0; k<depth; k++)); do
            if [[ -n ${PICK_SEARCH_BOX[${PICK_PATH[k]}]-} ]]; then search_boxes=$((search_boxes + 1)); fi
        done
        if ((!folded)) && [[ -n ${PICK_SEARCH_BOX[page_box]-} ]]; then search_boxes=$((search_boxes + 1)); fi
    fi
}

pick_render() {
    # Composes a page and its containers, then paints once. An interrupt
    # means the terminal is already restored and no new frame should start.
    [[ -z ${PICK_GOT_SIGNAL:-} ]] || return 1
    local rows cols width h d total drow title counter= pinned avail inner outer show_title show_columns
    local msg_rows msg_style hint_rows tab_spacer spacer msg_spacer depth=${#PICK_PATH[@]} bare=0 folded=0 k frame_at=0 content
    local search_boxes=0 search_rows=0 page_box=$PICK_ROOT box_width box_end review=0 menu=0 menu_rows=0 below=0 detail=-1
    local -a layout_mode=() layout_width=() layout_head=() layout_top=() layout_room=() layout_indent=() layout_light=()
    local -a layout_cells=() layout_column=() layout_active_row=()
    pick_term_size
    rows=$PICK_TROWS
    cols=$PICK_TCOLS
    if ((PICK_SEARCH_REPAINT)); then
        PICK_SEARCH_REPAINT=0
        if [[ $rows == "$PICK_PREV_ROWS" && $cols == "$PICK_PREV_COLS" ]] && pick_inline; then
            pick_search_repaint
            return
        fi
    fi
    PICK_SEARCH_PAINT_BOX=-1
    PICK_REVIEW_LINE=-1
    width=$((cols - 1)) # The inline painter keeps the last column free.
    PICK_AT=$PICK_CURSOR
    ((!PICK_LAYOUT_FOCUS && !PICK_REVIEW_FOCUS && PICK_SEARCH_EMPTY < 0 && PICK_SEARCH_EDIT < 0)) || PICK_AT=-1
    if ((PICK_AT >= 0)) && ! pick_focusable "${PICK_FOCUS[PICK_AT]:-}"; then PICK_AT=-1; fi
    pick_hint "$width"
    PICK_FRAME=(); PICK_FRAME_STYLE=(); PICK_FRAME_SPANS=()
    PICK_FRAME_LEFT=(); PICK_FRAME_RIGHT=(); PICK_FRAME_WIDTH=()
    if ((PICK_CONFIRMING)); then
        pick_render_confirm "$rows" "$width"
        pick_paint "$rows" "$cols"
        return
    fi
    [[ $PICK_MODE == single ]] || ((!PICK_COUNTS_DIRTY)) || pick_count_groups
    if pick_at_side_submit; then bare=1; depth=1; page_box=$PICK_SUBMIT_GROUP; fi
    if pick_inplace_review && pick_at_submit_entry; then review=1; fi
    if ((PICK_SEARCH_EMPTY == 0 && depth)); then page_box=$PICK_SUBMIT_GROUP; fi
    pick_count_search_boxes
    # A menu for the focused row takes the rows below it: its choices in a
    # box, or on one line when the box does not fit.
    if ((${#PICK_ROW_MENU[@]} && PICK_AT >= 0 && !bare && !review)); then menu_rows=3; fi
    pick_plan_frame "$rows" "$width"
    if ((!bare)); then
        # A column whose panel is hidden ends the frame, laid out as if
        # every panel showed.
        for ((k=0; k<depth; k++)); do
            [[ ${layout_mode[k]} == side && -z ${PICK_SIDE_SHOWN[${PICK_PATH[k]}]-} ]] || continue
            bare=1; folded=1; depth=$((k + 1)); menu_rows=0
            pick_count_search_boxes
            pick_plan_frame "$rows" "$width"
            break
        done
    fi
    total=${#PICK_DKIND[@]}
    below=$menu
    # The focused row's detail lines take list rows, unless its menu is open.
    if ((!menu_rows && PICK_AT >= 0 && !bare && !review)) && [[ $PICK_MODE == choices ]]; then
        detail=${PICK_FOCUS[PICK_CURSOR]}
        if ((detail < ${#PICK_LABEL[@]})) && [[ -n ${PICK_DETAIL[detail]-} ]]; then
            d=${PICK_DETAIL[detail]//[!$'\n']/}
            below=$((${#d} + 1))
        fi
    fi
    h=$((avail + 1 + menu))
    ((h <= total + below)) || h=$((total + below))
    ((below < h)) || below=$((h - 1))
    PICK_VIEW_ROWS=$h
    drow=${PICK_FOCUS_ROW[PICK_CURSOR]:-0}
    ((drow < PICK_OFFSET)) && PICK_OFFSET=$drow
    ((drow + below >= PICK_OFFSET + h)) && PICK_OFFSET=$((drow + below - h + 1))
    ((PICK_OFFSET > total + below - h)) && PICK_OFFSET=$((total + below - h))
    ((PICK_OFFSET < 0)) && PICK_OFFSET=0
    # Moving the offset forward can expose another ancestor header. Rebuild
    # until the focus fits; the reserved item row bounds the offset by drow.
    # The rows below the focus give way first, so the focus itself always fits.
    while ((total)); do
        pick_sticky "$((h - 1))"
        pinned=${#PICK_STICKY[@]}
        ((below < h - pinned)) || below=$((h - pinned - 1))
        ((below >= 0)) || below=0
        ((drow + below < PICK_OFFSET + h - pinned)) && break
        PICK_OFFSET=$((drow + below - h + pinned + 1))
    done
    ((!menu)) || menu=$below
    if [[ -n ${PICK_PROMPT-} ]]; then title=$PICK_PROMPT
    elif [[ $PICK_MODE == single ]]; then title='Choose one item'
    else title='Select items'; fi
    ((bare || review || total + below <= h)) || counter="  ($((PICK_CURSOR + 1))/${#PICK_FOCUS[@]})"
    # Shorten the prompt rather than the position it is followed by.
    pick_clip "$title" "$((width - ${#counter} - 6 * outer))"
    content=$frame_at
    frame_at=0
    if ((outer)); then
        pick_side_cap "$PICK_CLIPPED$counter" "$width" TITLE
        pick_frame_painted "$PICK_TEXT"
    elif ((show_title)); then pick_frame_row "$PICK_CLIPPED$counter" "$PICK_STYLE_TITLE"; fi
    frame_at=$content
    ((tab_spacer)) && pick_frame_row ''
    if ((search_rows && !folded)) && [[ -n ${PICK_SEARCH_BOX[page_box]-} ]]; then pick_search_frame "$page_box" "$inner"; fi
    if ((review)); then
        if ((bare)); then pick_review_frame "$inner" "$((avail + 1))"
        else pick_submit_frame "$inner" "$((avail + 1))"; fi
    elif ((PICK_SEARCH_EMPTY >= 0 && !bare)); then
        title=${PICK_GLABEL[PICK_SEARCH_EMPTY]}
        pick_frame_row "No matches${title:+ under $title}. Correct with Backspace or clear with Esc." "$PICK_STYLE_MUTED"
    elif ((!bare)); then pick_page_frame "$h" "$drow"; fi
    for ((k=depth - 1; k>=0; k--)); do
        pick_wrap_container "$k"
        if ((search_rows)) && [[ -n ${PICK_SEARCH_BOX[${PICK_PATH[k]}]-} ]]; then
            content=$frame_at
            frame_at=$((layout_top[k] - search_rows))
            box_width=${layout_width[k]}
            if ((!k && outer)); then box_width=$((box_width - 4)); fi
            pick_search_frame "${PICK_PATH[k]}" "$box_width"
            if ((!k && outer)); then
                box_end=$frame_at
                for ((d=box_end - search_rows; d<box_end; d++)); do
                    PICK_FRAME_LEFT[d]="$PICK_BOX_V ${PICK_FRAME_LEFT[d]-}"
                    PICK_FRAME_RIGHT[d]=" $PICK_BOX_V"
                    [[ -n ${PICK_FRAME_WIDTH[d]+set} ]] || PICK_FRAME_WIDTH[d]=$box_width
                done
            fi
            frame_at=$content
        fi
    done
    ((spacer)) && pick_frame_row ''
    for ((d=0; d<msg_rows; d++)); do
        if ((d == 0)) && [[ -n $PICK_FIELD ]]; then pick_frame_row "${PICK_WRAPPED[d]}"
        else pick_frame_row "${PICK_WRAPPED[d]}" "$msg_style"; fi
    done
    ((msg_spacer)) && pick_frame_row ''
    for ((d=0; d<hint_rows; d++)); do pick_frame_row "${PICK_HINT[d]}" "$PICK_STYLE_MUTED"; done
    pick_paint "$rows" "$cols"
}

pick_page_frame() {
    # $1 = viewport height, $2 = focused display row. Builds the page's
    # column headers, sticky headers and rows at the planned columns.
    local start=$PICK_OFFSET end=$((PICK_OFFSET + $1)) d g indent
    if ((show_columns)); then
        pick_column_line
        pick_frame_row "$PICK_ROW" "$PICK_STYLE_MUTED"
    fi
    for g in "${PICK_STICKY[@]}"; do
        pick_header_line "$g"
        pick_frame_row "$PICK_ROW" "$PICK_ROW_STYLE"
        end=$((end - 1))
    done
    # Automatic spacing at the top separates nothing. Trailing headers
    # introduce no visible items; explicit separators remain visible.
    if [[ ${PICK_DKIND[start]-} == blank ]]; then
        start=$((start + 1))
        end=$((end + 1))
    fi
    end=$((end - below))
    ((end <= total)) || end=$total
    while ((end - 1 > $2)) && [[ ${PICK_DKIND[end - 1]} == blank || ${PICK_DKIND[end - 1]} == header ]]; do end=$((end - 1)); done
    for ((d=start; d<end; d++)); do
        pick_render_row "$d"
        pick_frame_row "$PICK_ROW" "$PICK_ROW_STYLE" "$PICK_ROW_SPANS"
        ((d == $2 && below)) || continue
        if ((menu)); then pick_row_menu_frame "${PICK_ROW%%[! ]*}  "
        else pick_detail_frame "$detail" "${PICK_ROW%%[! ]*}    "; fi
    done
}

pick_detail_frame() {
    # $1 = row, $2 = indent of the lines. Draws the first $below lines of
    # PICK_DETAIL muted: each label, then each mark under the start of the
    # part of the value it belongs to, as pick_value_parts finds them.
    local idx=$1 indent=$2 text=${PICK_DETAIL[$1]} line row cell at j k limit=9999
    local -a marks
    # The label and each cell take two cells after their column.
    at=$((PICK_VALUE_COLUMN + 2))
    for k in "${!PICK_CELL_COLUMNS[@]}"; do
        ((PICK_CELL_COLUMNS[k] == 0)) || at=$((at + PICK_CELL_COLUMNS[k] + 2))
    done
    if pick_value_aligned && ((PICK_VALUE_WIDTH)); then
        pick_fit "${PICK_SHOWN[idx]}" "$PICK_VALUE_WIDTH" "${PICK_COLUMN_ALIGN[PICK_CELL_COUNT + 1]}"
        at=$((at + PICK_FITTED_START))
        limit=$((PICK_VALUE_WIDTH - PICK_FITTED_START))
    fi
    pick_value_parts "$idx"
    for ((k=0; k<below; k++)); do
        line=${text%%$'\n'*}
        if [[ $line == "$text" ]]; then text=; else text=${text#*$'\n'}; fi
        marks=()
        if [[ $line == *$'\t'* ]]; then
            row=${line#*$'\t'}
            line=${line%%$'\t'*}
            pick_split_tabs "$row"
            marks=("${PICK_SPLIT_TABS[@]}")
        fi
        pick_fit "$line" "$((at - ${#indent} - 2))"
        row=$indent$PICK_FITTED
        cell=$at
        for ((j=0; j<${#marks[@]} && j<${#PICK_PART_CELLS[@]}; j++)); do
            ((PICK_PART_CELLS[j] < limit)) || break
            while ((cell < at + PICK_PART_CELLS[j])); do row+=' '; cell=$((cell + 1)); done
            pick_clip "${marks[j]}" 9999
            row+=${marks[j]}
            cell=$((cell + PICK_WIDTH))
        done
        pick_frame_row "${row%"${row##*[! ]}"}" "$PICK_STYLE_MUTED"
    done
}

pick_value_parts() {
    # $1 = row; sets PICK_PART_CELLS and PICK_PART_CHARS to where each part of
    # its shown value starts, in cells and in characters. Parts are separated
    # by ', ', as pick_keybinding_format separates keys.
    local text=${PICK_SHOWN[$1]} part cells=0 chars=0
    PICK_PART_CELLS=()
    PICK_PART_CHARS=()
    while :; do
        PICK_PART_CELLS[${#PICK_PART_CELLS[@]}]=$cells
        PICK_PART_CHARS[${#PICK_PART_CHARS[@]}]=$chars
        part=${text%%, *}
        [[ $part != "$text" ]] || break
        pick_clip "$part, " 9999
        cells=$((cells + PICK_WIDTH))
        chars=$((chars + ${#part} + 2))
        text=${text#*, }
    done
}

pick_split_tabs() {
    # $1 = text; fills PICK_SPLIT_TABS with its tab-separated fields.
    local text=$1
    PICK_SPLIT_TABS=()
    while :; do
        PICK_SPLIT_TABS[${#PICK_SPLIT_TABS[@]}]=${text%%$'\t'*}
        [[ $text == *$'\t'* ]] || break
        text=${text#*$'\t'}
    done
}

pick_row_menu_frame() {
    # $1 = indent that aligns the menu with the focused row's label. Draws
    # PICK_ROW_MENU as buttons, boxed when the planned rows allow.
    local indent=$1 rule
    if ((menu < 3)) || ! pick_row_menu_fit "$((inner - ${#indent} - 3))"; then
        pick_row_menu_fit "$((inner - ${#indent}))"
        pick_shift_spans "${#indent}"
        pick_frame_row "$indent$PICK_ROW" '' "$PICK_ROW_SPANS"
        return 0
    fi
    pick_box_rule "$((PICK_WIDTH + 1))"
    rule=$PICK_RULE
    pick_shift_spans "$((${#indent} + 2))"
    pick_frame_row "$indent$PICK_BOX_TL$rule$PICK_BOX_TR"
    pick_frame_row "$indent$PICK_BOX_V $PICK_ROW$PICK_BOX_V" '' "$PICK_ROW_SPANS"
    pick_frame_row "$indent$PICK_BOX_BL$rule$PICK_BOX_BR"
}

pick_row_menu_fit() {
    # $1 = cells; sets PICK_ROW, PICK_ROW_SPANS, and PICK_WIDTH to the buttons
    # from the first one on that fit with the current one, as < and > mark the
    # ones left out. Fails when the current one does not fit at all.
    local room=$1 first last n=${#PICK_ROW_MENU[@]} at=$PICK_ROW_MENU_AT
    for ((first=0; first<=at; first++)); do
        for ((last=n - 1; last>=at; last--)); do
            PICK_ROW=
            PICK_ROW_SPANS=
            pick_buttons "$((at - first))" "${PICK_ROW_MENU[@]:first:last - first + 1}"
            ((last == n - 1)) || PICK_ROW="$PICK_ROW>"
            if ((first)); then PICK_ROW="<$PICK_ROW"; pick_shift_spans 1; fi
            pick_clip "$PICK_ROW" 9999
            ((PICK_WIDTH > room)) || return 0
        done
    done
    return 1
}

pick_shift_spans() {
    # $1 = cells put before PICK_ROW; moves the offsets in PICK_ROW_SPANS.
    local -a spans=($PICK_ROW_SPANS)
    local k
    PICK_ROW_SPANS=
    for ((k=0; k<${#spans[@]}; k+=2)); do
        PICK_ROW_SPANS="$PICK_ROW_SPANS $((spans[k] + $1)) ${spans[k + 1]}"
    done
}

pick_paint() {
    # $1 = rows, $2 = width; puts the frame on the screen.
    local rows=$1 cols=$2
    if [[ -n $PICK_PREV_ROWS && ( $rows != "$PICK_PREV_ROWS" || $cols != "$PICK_PREV_COLS" ) ]]; then
        # A resize may reflow the painted lines, so their height is unknown;
        # repaint from a cleared screen instead of erasing by line count.
        # A handler may have run during the size probe; the refusal lives in
        # pick_clear_screen itself so this clear cannot be missed.
        pick_clear_screen || return 1
        PICK_PREV_COUNT=0
    fi
    PICK_PREV_ROWS=$rows
    PICK_PREV_COLS=$cols
    # Propagate the refusal: assigning PICK_PREV_COUNT afterwards would mask
    # a nonzero return into a successful render.
    pick_emit_frame "$cols" || return 1
    PICK_PREV_COUNT=${#PICK_FRAME[@]}
}

pick_render_row() {
    # $1 = display row; sets PICK_ROW, PICK_ROW_STYLE, and PICK_ROW_SPANS.
    local d=$1
    PICK_ROW=
    PICK_ROW_STYLE=
    PICK_ROW_SPANS=
    case ${PICK_DKIND[d]-} in
        header) pick_header_line "${PICK_DREF[d]}" ;;
        separator)
            PICK_ROW=${PICK_SEPARATOR_LABEL[${PICK_DREF[d]}]:-'---------------'}
            PICK_ROW_STYLE=$PICK_STYLE_MUTED
            ;;
        item) pick_item_line "${PICK_FOCUS[${PICK_DREF[d]}]}" "${PICK_DREF[d]}" ;;
    esac
}

pick_header_line() {
    local g=$1 level indent=
    for ((level=1; level<PICK_GLEVEL[g] - PICK_GLEVEL[PICK_ROOT]; level++)); do indent="$indent  "; done
    PICK_TITLE=${PICK_GLABEL[g]}
    [[ $PICK_MODE == choices ]] || pick_group_title "$g"
    PICK_ROW="$indent$PICK_TITLE"
    PICK_ROW_STYLE=$PICK_STYLE_GROUP
}

pick_group_title() {
    # $1 = group. Sets PICK_TITLE to its label and counts: selected and
    # total checkboxes, or the number of value rows that changed.
    local g=$1
    PICK_TITLE=${PICK_GLABEL[$1]}
    [[ $PICK_MODE != single ]] || return 0
    # The submit tab counts the rows of every tab.
    ((g != PICK_SUBMIT_GROUP)) || g=0
    PICK_GTOT=${PICK_GTOTS[g]:-0}
    PICK_GSEL=${PICK_GSELS[g]:-0}
    if [[ $PICK_MODE != choices ]]; then PICK_TITLE="$PICK_TITLE ($PICK_GSEL/$PICK_GTOT)"
    elif ((PICK_GSEL)); then PICK_TITLE="$PICK_TITLE ($PICK_GSEL)"; fi
}

pick_wrap_container() {
    # $1 = path index. Fills the reserved prefix and surrounds the built
    # block through frame_at, leaving that cursor after the new block.
    local level=$1 g=${PICK_PATH[$1]} cols=${layout_width[$1]} focus=$((PICK_LAYOUT_FOCUS == $1 + 1 && PICK_SEARCH_EDIT < 0 && !PICK_REVIEW_FOCUS))
    local top=${layout_top[$1]} end=$frame_at at d IFS=' '
    ((layout_head[level])) || return 0
    if [[ ${layout_mode[level]} == side ]]; then pick_wrap_side "$level" "$g" "$focus"; return; fi
    local -a entries=()
    pick_view_entries "$g"
    frame_at=$top
    if [[ ${layout_mode[level]} == bar ]]; then
        pick_bar_row "${layout_indent[level]}" "$cols" "$at" "$focus" 0 "${entries[@]}"
        frame_at=$end
        return 0
    fi
    local bar_pad=' '
    if ((!layout_light[level])); then
        bar_pad='  '
        local PICK_BOX_H=$PICK_HEAVY_H PICK_BOX_V=$PICK_HEAVY_V PICK_BOX_TL=$PICK_HEAVY_TL
        local PICK_BOX_TR=$PICK_HEAVY_TR PICK_BOX_BL=$PICK_HEAVY_BL PICK_BOX_BR=$PICK_HEAVY_BR
    fi
    pick_folder_rows "$cols" "$at" "$focus" "${entries[@]}"
    local inside=$((cols - 4))
    for ((d=frame_at; d<end; d++)); do
        PICK_FRAME_LEFT[d]="$PICK_BOX_V ${PICK_FRAME_LEFT[d]-}"
        PICK_FRAME_RIGHT[d]+=" $PICK_BOX_V"
        [[ -n ${PICK_FRAME_WIDTH[d]+set} ]] || PICK_FRAME_WIDTH[d]=$inside
    done
    frame_at=$end
    pick_box_rule "$((cols - 2))"
    pick_frame_row "$PICK_BOX_BL$PICK_RULE$PICK_BOX_BR"
}

pick_bar_row() {
    # $1 = cells to indent by, $2 = width, then the arguments of
    # pick_bar_line after its width; adds the bar as a row, indented and
    # clipped to the width.
    local indent=$1 cols=$(($2 - $1)) k spans= IFS=' '
    local -a sp=()
    shift 2
    pick_bar_line "$cols" "$@"
    if ((!indent)); then pick_frame_row "$PICK_ROW" '' "$PICK_ROW_SPANS"; return 0; fi
    pick_clip "$PICK_ROW" "$cols"
    sp=($PICK_ROW_SPANS)
    for ((k=0; k<${#sp[@]}; k+=2)); do
        ((sp[k] <= ${#PICK_CLIPPED})) || break
        spans="$spans $((sp[k] + indent)) ${sp[k + 1]}"
    done
    printf -v k '%*s' "$indent" ''
    pick_frame_row "$k$PICK_CLIPPED" '' "0 PLAIN$spans $((indent + ${#PICK_CLIPPED})) PLAIN"
}

pick_folder_rows() {
    # $1 = width, $2 = active tab, $3 = 1 while focused, then entry groups.
    # Adds the folder's top with the active tab opening into its frame.
    local cols=$1 left right edge line pad
    pick_bar_line "$cols" "$2" "$3" 1 "${@:4}"
    left=$PICK_BAR_LEFT
    right=$PICK_BAR_RIGHT
    edge=$((cols - 1))
    ((edge >= right)) || edge=$right
    printf -v line '%*s' "$left" ''
    pick_box_rule "$((right - left - 1))"
    pick_frame_row "$line$PICK_BOX_TL$PICK_RULE$PICK_BOX_TR"
    pick_frame_row "$PICK_ROW" '' "$PICK_ROW_SPANS"
    # A wall at the edge runs on down as the frame's; elsewhere it turns
    # along the top of the frame.
    line=$PICK_BOX_V
    if ((left > 0)); then pick_box_rule "$((left - 1))"; line=$PICK_BOX_TL$PICK_RULE$PICK_BOX_BR; fi
    printf -v pad '%*s' "$((right - left - 1))" ''
    line+=$pad
    if ((right == edge)); then line+=$PICK_BOX_V
    else pick_box_rule "$((edge - right - 1))"; line+=$PICK_BOX_BL$PICK_RULE$PICK_BOX_TR; fi
    pick_frame_row "$line"
}

pick_frame_painted() {
    # $1 = painted text of known width; adds it with no unpainted body.
    pick_frame_row ''
    PICK_FRAME_LEFT[frame_at - 1]=$1
    PICK_FRAME_WIDTH[frame_at - 1]=0
}

pick_paint_role() {
    # $1 = role, $2 = text; sets PICK_TEXT to the text in the role's style.
    local style=PICK_STYLE_$1
    PICK_TEXT=$2
    [[ -z ${!style} || -z $2 ]] || PICK_TEXT=${!style}$2$PICK_STYLE_RESET
}

pick_side_cap() {
    # $1 = title, $2 = width, $3 = role of the title; sets PICK_TEXT to a top
    # border that wide with the title at its left.
    pick_clip "$1" "$(($2 - 6))"
    pick_box_rule "$(($2 - 5 - PICK_WIDTH))"
    pick_paint_role "$3" "$PICK_CLIPPED"
    PICK_TEXT="$PICK_BOX_TL$PICK_BOX_H $PICK_TEXT $PICK_RULE$PICK_BOX_TR"
}

pick_side_list() {
    # $1 = path index, $2 = width. The column's section rows and natural
    # width are fixed; only the active entry adds borders.
    local level=$1 group=${PICK_PATH[$1]} g at cells max=$(($2 / 3)) IFS=' '
    local -a entries=() lines
    if [[ -z ${PICK_SIDE_WIDTH[group]+set} ]]; then
        entries=(${PICK_ENTRIES[group]})
        pick_prepare_side "$group" 1 "${entries[@]}"
    fi
    pick_view_entries "$group"
    if [[ ${PICK_SIDE_ENTRIES[group]} != "${entries[*]}" ]]; then pick_prepare_side "$group" 0 "${entries[@]}"; fi
    g=${entries[at]}
    at=${PICK_SIDE_ROW[g]}
    cells=${PICK_SIDE_WIDTH[group]}
    layout_active_row[level]=$at
    layout_cells[level]=$((cells <= max ? cells : max))
    if ((g == PICK_SUBMIT_GROUP || (folded && level == depth - 1))); then
        layout_column[level]=${PICK_SIDE_LINES[group]}
    else
        lines=(${PICK_SIDE_LINES[group]})
        lines=("${lines[@]:0:at}" top "active:$g" bottom "${lines[@]:at+1}")
        layout_column[level]="${lines[*]}"
    fi
}

pick_prepare_side() {
    local group=$1 measure=$2 g head=-1 section cells=0 IFS=' '
    local -a lines=()
    shift 2
    PICK_SIDE_ENTRIES[group]="$*"
    # Favorites head the column even when there are none.
    if [[ -n ${PICK_FAV_LABEL[group]-} ]]; then
        head=-2
        lines+=("favorites:$group")
        if ((measure)); then pick_side_measure "$group" 2 favorites; fi
    fi
    for g in "$@"; do
        if ((g == PICK_SUBMIT_GROUP)); then
            lines+=(blank)
            PICK_SIDE_ROW[g]=${#lines[@]}
            lines+=("submit:$g")
            if ((measure)); then pick_side_measure "$g" 2; fi
            continue
        fi
        section=${PICK_GPARENT[g]}
        [[ -z ${PICK_FAV_ON[g]-} ]] || section=-2
        if ((section != head)); then
            head=$section
            ((!${#lines[@]})) || lines+=(blank)
            lines+=("header:$head")
            if ((measure)); then pick_side_measure "$head" 2; fi
        fi
        PICK_SIDE_ROW[g]=${#lines[@]}
        lines+=("tab:$g")
        if ((measure)); then
            pick_side_measure "$g" 4
            # Any entry may become a favorite, which names its section.
            [[ -z ${PICK_FAV_LABEL[group]-} ]] || pick_side_measure "$g" 4 favorite
        fi
    done
    PICK_SIDE_LINES[group]="${lines[*]}"
    if ((measure)); then PICK_SIDE_WIDTH[group]=$cells; fi
}

pick_favorite_title() {
    # $1 = left tab, PICK_TITLE its title, $2 = cells it may take; puts its
    # section's label before it, since entries of different sections may
    # share a label. The section's label is shortened first, down to its
    # first character, and the fit then clips the end of the line.
    local section=${PICK_GLABEL[${PICK_GPARENT[$1]}]} rest=" - $PICK_TITLE" room
    [[ -n $section ]] || return 0
    if [[ -n ${2-} ]]; then
        pick_clip "$section$rest" "$2"
        if [[ $PICK_CLIPPED != "$section$rest" ]]; then
            pick_clip "$rest" 9999
            room=$(($2 - PICK_WIDTH - ${#PICK_ELLIPSIS}))
            # Two cells hold any first character.
            ((room >= 2)) || room=2
            pick_clip "$section" "$room"
            section=$PICK_CLIPPED$PICK_ELLIPSIS
        fi
    fi
    PICK_TITLE=$section$rest
}

pick_side_measure() {
    # $1 = group, $2 = indent, $3 = favorites for the subhead of the column
    # $1, favorite for $1 as a favorite. Grows the caller's column to fit
    # its widest possible count, so changes do not move the panel.
    pick_group_title "$1"
    case $PICK_MODE in
        choices) PICK_TITLE="${PICK_GLABEL[$1]} ($PICK_GTOT)" ;;
        multi|dependencies) PICK_TITLE="${PICK_GLABEL[$1]} ($PICK_GTOT/$PICK_GTOT)" ;;
    esac
    case ${3-} in
        favorites) PICK_TITLE=${PICK_FAV_LABEL[$1]} ;;
        favorite) pick_favorite_title "$1" ;;
    esac
    pick_clip "$PICK_TITLE" 9999
    (($2 + PICK_WIDTH + 2 <= cells)) || cells=$(($2 + PICK_WIDTH + 2))
}

pick_side_cell() {
    # $1 = kind[:group], $2 = width, $3 = focus. Sets PICK_TEXT to the
    # column cell and the panel's adjacent wall, if there is one.
    local kind=${1%%:*} cells=$2 indent=4 role=PLAIN wall=$PICK_BOX_V lead label seg
    ((!bare)) || wall=' '
    case $kind in
        top|bottom)
            pick_box_rule "$((cells - 1))"
            if [[ $kind == top ]]; then PICK_TEXT="$PICK_BOX_TL$PICK_RULE$PICK_BOX_BR "
            else PICK_TEXT="$PICK_BOX_BL$PICK_RULE$PICK_BOX_TR "; fi
            return 0
            ;;
        tab|active) ;;
        header|favorites) indent=2 role=GROUP ;;
        submit) indent=2; ((!$3 || !bare)) || [[ ${1#*:} != "$active" ]] || role=TAB ;;
        *) printf -v PICK_TEXT '%*s' "$cells" ''; PICK_TEXT+="$wall "; return 0 ;;
    esac
    local g=${1#*:} cols=$((cells - indent - 2))
    if [[ $kind == favorites ]]; then PICK_TITLE=${PICK_FAV_LABEL[g]}
    else
        pick_group_title "$g"
        [[ -z ${PICK_FAV_ON[g]-} ]] || pick_favorite_title "$g" "$cols"
    fi
    if [[ ${PICK_SIDE_COLS[g]-} != "$cols" || ${PICK_SIDE_TEXT[g]-} != "$PICK_TITLE" ]]; then
        pick_fit "$PICK_TITLE" "$cols"
        PICK_SIDE_COLS[g]=$cols
        PICK_SIDE_TEXT[g]=$PICK_TITLE
        PICK_SIDE_FIT[g]=$PICK_FITTED
    else PICK_FITTED=${PICK_SIDE_FIT[g]}; fi
    label=${PICK_FITTED%"${PICK_FITTED##*[! ]}"}
    printf -v lead '%*s' "$((indent - 1))" ''
    seg=" $label "
    if [[ $kind == active ]]; then
        wall=' '
        lead=$PICK_BOX_V${lead#?}
        role=FOCUS
        ((!$3)) || role=TAB
    elif ((folded && g == active)); then
        role=FOCUS
        ((!$3)) || role=TAB
    fi
    # Without reverse video the focus shows as a mark.
    [[ $role != TAB || -n $PICK_STYLE_TAB ]] || { lead=${lead%?}; seg="> $label "; }
    pick_paint_role "$role" "$seg"
    if [[ $kind == submit && -n $PICK_STYLE_MUTED ]] && pick_submit_waits; then
        PICK_TEXT=$PICK_STYLE_MUTED$PICK_TEXT$PICK_STYLE_RESET
    fi
    PICK_TEXT=$lead$PICK_TEXT${PICK_FITTED:${#label}+1}$wall' '
}

pick_wrap_side() {
    # $1 = path index, $2 = group, $3 = focus. Wraps the block with the
    # panel and a column that scrolls to keep the active entry in view.
    local level=$1 group=$2 top=${layout_top[$1]} cells=${layout_cells[$1]} cols=${layout_width[$1]}
    local width start n end r d off=0 edge= wall= blank side=$PICK_BOX_V span=3 cap limit cell IFS=' '
    local -a column=(${layout_column[level]}) entries=(${PICK_ENTRIES[group]})
    local active=${entries[PICK_ENTRY_AT[group]]}
    width=$((cols - cells - 4))
    if ((outer && level == 0)); then edge="$PICK_BOX_V "; wall=" $PICK_BOX_V"; width=$((width - 4)); fi
    if ((bare)); then side=' '; span=1; fi
    start=$((top + 1))
    n=$((frame_at - start))
    limit=${layout_room[level]}
    ((limit <= ${#column[@]})) || limit=${#column[@]}
    for ((; n<limit; n++)); do pick_frame_row ''; done
    end=$frame_at
    ((layout_active_row[level] + span <= n)) || off=$((layout_active_row[level] + span - n))
    printf -v blank '%*s' "$cells" ''
    if ((bare)); then printf -v cap '%*s' "$((width + 4))" ''
    else
        pick_side_cap "${PICK_GLABEL[${entries[PICK_ENTRY_AT[group]]}]}" "$((width + 4))" PLAIN
        cap=$PICK_TEXT
    fi
    frame_at=$top
    pick_frame_painted "$edge$blank$cap$wall"
    for ((r=0; r<n; r++)); do
        d=$((start + r))
        cell=${column[off + r]-}
        pick_side_cell "$cell" "$cells" "$3"
        PICK_FRAME_LEFT[d]=$edge$PICK_TEXT${PICK_FRAME_LEFT[d]-}
        # A hidden panel leaves its room to the descriptions of the tabs.
        if ((folded)) && [[ $cell == tab:* && -n ${PICK_GROUP_DESCRIPTION[${cell#tab:} - 1]-} ]]; then
            pick_clip "${PICK_GROUP_DESCRIPTION[${cell#tab:} - 1]}" "$width"
            PICK_FRAME[d]=$PICK_CLIPPED
            PICK_FRAME_STYLE[d]=$PICK_STYLE_MUTED
        fi
        PICK_FRAME_RIGHT[d]+=" $side$wall"
        [[ -n ${PICK_FRAME_WIDTH[d]+set} ]] || PICK_FRAME_WIDTH[d]=$width
    done
    frame_at=$end
    if ((!bare)); then pick_box_rule "$((width + 2))"; cap=$PICK_BOX_BL$PICK_RULE$PICK_BOX_BR; fi
    pick_frame_painted "$edge$blank$cap$wall"
    if ((outer && level == 0)); then
        pick_box_rule "$((cols - 2))"
        pick_frame_row "$PICK_BOX_BL$PICK_RULE$PICK_BOX_BR"
    fi
}

pick_box_rule() {
    # $1 = cells; sets PICK_RULE to a horizontal line that long.
    PICK_RULE=
    (($1 > 0)) || return 0
    printf -v PICK_RULE '%*s' "$1" ''
    PICK_RULE=${PICK_RULE// /$PICK_BOX_H}
}

pick_bar_line() {
    # $1 = width, $2 = active tab, $3 = 1 while the bar has the focus, $4 = 1
    # to frame the active tab, then the groups of the tabs. Sets PICK_ROW and
    # PICK_ROW_SPANS, and when framed PICK_BAR_LEFT and PICK_BAR_RIGHT to the
    # cells of the walls; every tab then has a free cell on each side, so a
    # wall moves no label. The active tab and the submit tab, which is the
    # last one, always show. The neighbors of the active one join while they
    # fit, and < > stand for the tabs left out. Labels take bar_pad of the
    # caller around them, or one space.
    local cols=$1 at=$2 focus=$3 box=$4 n k m first last used total grew cell=0 wall=0
    shift 4
    local -a groups=("$@") text=() cells=()
    n=${#groups[@]}
    total=0
    for ((k=0; k<n; k++)); do
        pick_group_title "${groups[k]}"
        text[k]="${bar_pad:- }$PICK_TITLE${bar_pad:- }"
        if ((k != at)); then :
        elif ((box)); then ((!focus)) || [[ -n $PICK_STYLE_TAB ]] || text[k]="${bar_pad#?}> $PICK_TITLE$bar_pad"
        elif ((focus)); then [[ -n $PICK_STYLE_TAB ]] || text[k]="[> $PICK_TITLE]"
        elif [[ -z $PICK_STYLE_ACTIVE ]]; then text[k]="[$PICK_TITLE]"; fi
        pick_clip "${text[k]}" 9999
        cells[k]=$PICK_WIDTH
        total=$((total + PICK_WIDTH))
    done
    total=$((total + n - 1 + 2 * box))
    m=$n
    ((groups[n - 1] != PICK_SUBMIT_GROUP)) || m=$((n - 1))
    first=0; last=$((m - 1))
    if ((total > cols)); then
        cols=$((cols - box))
        ((m == n)) || cols=$((cols - cells[m] - 1))
        first=$at
        ((first < m)) || first=$((m - 1))
        last=$first
        used=$((cells[first] + 2 + 4 * box))
        grew=1
        if ((at == m && used > cols)); then first=$m; grew=0; fi
        while ((grew)); do
            grew=0
            if ((last < m - 1)) && ((used + 1 + cells[last + 1] <= cols)); then
                last=$((last + 1)); used=$((used + 1 + cells[last])); grew=1
            fi
            if ((first > 0)) && ((used + 1 + cells[first - 1] <= cols)); then
                first=$((first - 1)); used=$((used + 1 + cells[first])); grew=1
            fi
        done
    fi
    PICK_ROW=
    PICK_ROW_SPANS='0 MUTED'
    PICK_BAR_LEFT=-1
    PICK_BAR_RIGHT=-1
    # Framed, a space keeps < and > off the walls.
    if ((first > 0)); then PICK_ROW='<'; cell=1; fi
    if ((first > 0 && box)); then PICK_ROW+=' '; cell=2; fi
    if ((box)); then wall=$((first == at)); pick_bar_gap; fi
    for ((k=first; k<=last; k++)); do
        if ((k > first)); then
            ((!box || k != at)) || wall=1
            pick_bar_gap 1
        fi
        pick_bar_tab "$k"
    done
    if ((last < m - 1)); then
        if ((box)); then
            pick_bar_gap
            PICK_ROW_SPANS="$PICK_ROW_SPANS ${#PICK_ROW} MUTED"
            PICK_ROW+=' '
            cell=$((cell + 1))
        fi
        PICK_ROW="$PICK_ROW>"
        cell=$((cell + 1))
    fi
    if ((m < n)); then
        ((!box || m != at)) || wall=1
        pick_bar_gap
        pick_bar_tab "$m"
    fi
    ((!box)) || pick_bar_gap
}

pick_bar_gap() {
    # $1 = 1 between two tabs. Adds a free cell beside a tab for
    # pick_bar_line, or a wall beside the framed one.
    ((!wall && !${1:-0})) || PICK_ROW_SPANS="$PICK_ROW_SPANS ${#PICK_ROW} PLAIN"
    if ((wall)); then PICK_ROW+=$PICK_BOX_V; else PICK_ROW+=' '; fi
    cell=$((cell + 1))
    wall=0
}

pick_bar_tab() {
    # $1 = tab; adds it to PICK_ROW for pick_bar_line.
    local role=PLAIN
    if (($1 == at)); then
        if ((focus)); then role=TAB
        elif ((box)); then role=FOCUS
        else role=ACTIVE; fi
        if ((box)); then
            PICK_BAR_LEFT=$((cell - 1))
            PICK_BAR_RIGHT=$((cell + cells[$1]))
            wall=1
        fi
    fi
    PICK_ROW_SPANS="$PICK_ROW_SPANS ${#PICK_ROW} $role"
    PICK_ROW=$PICK_ROW${text[$1]}
    PICK_ROW_SPANS="$PICK_ROW_SPANS ${#PICK_ROW} MUTED"
    cell=$((cell + cells[$1]))
}

pick_submit_action() {
    # $1 = focus position of an action on the submit page; sets PICK_TEXT
    # to its label and fails when it acts as Cancel.
    if ((${#PICK_SUBMIT_ACTIONS[@]})); then
        PICK_TEXT=${PICK_SUBMIT_ACTIONS[$1]}
        [[ ${PICK_SUBMIT_CANCEL[$1]-} != 1 ]]
    elif (($1 == 0)); then PICK_TEXT=Submit
    else PICK_TEXT=Cancel; return 1; fi
}

pick_submit_line() {
    # $1 = focus position of an action on the submit page. Labels are read
    # at each draw, so PICK_ON_CHANGE may change them.
    local waits=0
    if pick_submit_action "$1" && pick_submit_waits; then waits=1; fi
    PICK_ROW=$PICK_TEXT
    PICK_ROW_STYLE=
    PICK_ROW_SPANS=
    PICK_NOTES=
    if (($1 == PICK_AT)); then
        PICK_ROW="> $PICK_ROW"
        PICK_ROW_STYLE=$PICK_STYLE_FOCUS
    else PICK_ROW="  $PICK_ROW"; fi
    ((!waits)) || PICK_ROW_STYLE+=$PICK_STYLE_MUTED
}

pick_item_line() {
    local idx=$1 pos=$2 mark="[ ]" notes why= reqs= k j g indent= number= n=${#PICK_FOCUS[@]}
    if ((idx >= ${#PICK_LABEL[@]})); then pick_submit_line "$pos"; return 0; fi
    g=${PICK_IGROUP[idx]}
    for ((k=PICK_GLEVEL[PICK_ROOT]; k<PICK_GLEVEL[g]; k++)); do indent="$indent  "; done
    if [[ $PICK_MODE == choices ]]; then pick_value_line "$idx" "$pos" "$indent"; return 0; fi
    notes=${PICK_NOTE[idx]-}
    PICK_ROW_STYLE=
    [[ -z ${PICK_DISABLED[idx]:-} ]] || PICK_ROW_STYLE=$PICK_STYLE_MUTED
    if [[ $PICK_MODE == single ]]; then
        mark=
    elif [[ ${PICK_STATE[idx]:-0} == 1 ]]; then
        mark="[x]"
    fi
    # A checked row explains what keeps it checked; an unchecked row shows
    # what checking it would add.
    if [[ $PICK_MODE == dependencies && ${PICK_STATE[idx]:-0} == 1 ]]; then
        if [[ -n ${PICK_FLOCK[idx]:-} ]]; then
            why="required by ${PICK_FLOCK[idx]}"
            [[ ${PICK_DEPENDENCY_MODE:-cascade} != lock ]] || why="$why; locked"
        elif [[ ${PICK_DIRECT[idx]:-0} != 1 ]]; then
            why=auto
        fi
    elif [[ $PICK_MODE == dependencies ]]; then
        pick_split_csv "${PICK_DEPS[idx]-}"
        for ((k=0; k<${#PICK_SPLIT[@]}; k++)); do
            pick_find_id_into "${PICK_SPLIT[k]}" j
            [[ $j -lt 0 ]] && continue
            [[ -z $reqs ]] || reqs="$reqs, "
            reqs="$reqs${PICK_LABEL[j]}"
        done
        [[ -z $reqs ]] || why="requires $reqs"
    fi
    [[ -z $why ]] || notes="${notes:+$notes; }$why"
    [[ -z ${PICK_DISABLED[idx]:-} ]] || notes="${notes:+$notes; }${PICK_DISABLED[idx]}"
    if ((pos == PICK_AT)); then
        PICK_ROW="$indent> "
        PICK_ROW_STYLE=$PICK_STYLE_FOCUS
    else PICK_ROW="$indent  "; fi
    [[ ${PICK_NUMBERS:-0} != 1 ]] || printf -v number '%*d. ' "${#n}" "$((pos + 1))"
    PICK_ROW="$PICK_ROW$number${mark:+$mark }${PICK_LABEL[idx]}"
    PICK_ROW_SPANS="${#PICK_ROW} MUTED"
    PICK_ROW="$PICK_ROW${notes:+  $notes}"
}
