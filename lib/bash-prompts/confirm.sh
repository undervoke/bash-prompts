# bash-prompts: submit review, inline or on a confirmation screen.
# Function definitions only; sourced in the caller shell by lib/bash-prompts.sh.

pick_confirm_open() {
    # The rows stay as they are behind the screen. The review may refuse.
    PICK_REVIEW_NOTE=()
    PICK_REVIEW_MESSAGE=
    if [[ -n ${PICK_REVIEW-} ]] && ! "$PICK_REVIEW"; then
        pick_message "$PICK_STYLE_ERROR" "${PICK_REVIEW_MESSAGE:-These values cannot be submitted.}"
        return 0
    fi
    PICK_MSG=
    PICK_CONFIRMING=1
    PICK_CONFIRM_AT=0
    PICK_CONFIRM_OFFSET=0
    PICK_CONFIRM_COLS=
}

pick_confirm_action() {
    # Enter and Space always run the focused action here, so a Submit key
    # that is held down does not go through both screens.
    local action=$PICK_KEY_ACTION
    PICK_KEY_ACTION=
    case $PICK_PRESSED in Enter|Space) action=choose ;; esac
    case $action in
        up) ((PICK_CONFIRM_OFFSET == 0)) || PICK_CONFIRM_OFFSET=$((PICK_CONFIRM_OFFSET - 1)) ;;
        down) PICK_CONFIRM_OFFSET=$((PICK_CONFIRM_OFFSET + 1)) ;;
        left|right|prev_value|next_value|prev_tab|next_tab) PICK_CONFIRM_AT=$((1 - PICK_CONFIRM_AT)) ;;
        choose)
            if ((PICK_CONFIRM_AT == 0)); then PICK_KEY_ACTION=confirmed
            else PICK_CONFIRMING=0; fi
            ;;
        back|cancel|leave) PICK_CONFIRMING=0 ;;
    esac
}

pick_inplace_review() {
    ((PICK_SUBMIT_GROUP >= 0)) && [[ -n $PICK_REVIEW_TITLE ]]
}

pick_submit_waits() {
    # On its entry, Submit stays dim until the in-place review lets it submit.
    pick_inplace_review && pick_at_submit_entry && [[ $PICK_REVIEW_STATE != ready ]]
}

pick_at_submit_entry() {
    pick_on_submit_page || pick_at_side_submit
}

pick_review_open() {
    local status=0
    PICK_REVIEW_NOTE=()
    PICK_REVIEW_MESSAGE=
    PICK_REVIEW_GENERATION=$PICK_VALUE_GENERATION
    PICK_CONFIRM_PROMPT=$PICK_REVIEW_TITLE
    PICK_CONFIRM_OFFSET=0
    PICK_CONFIRM_COLS=
    PICK_REVIEW_SPIN=0
    if [[ -n ${PICK_REVIEW_START-} ]]; then
        PICK_REVIEW_HOOK=1
        "$PICK_REVIEW_START" || status=$?
        if [[ -n $PICK_REVIEW_PID ]]; then
            PICK_REVIEW_STATE=running
            if ((status)); then pick_review_cancel; pick_review_result "$status"; fi
            PICK_REVIEW_HOOK=0
            return 0
        fi
        if ((!status)); then pick_review_finish 0; return; fi
        PICK_REVIEW_HOOK=0
    elif [[ -n ${PICK_REVIEW-} ]]; then
        PICK_REVIEW_HOOK=1
        "$PICK_REVIEW" || status=$?
        PICK_REVIEW_HOOK=0
    fi
    pick_review_result "$status"
}

pick_review_result() {
    if (($1 == 0)); then PICK_REVIEW_STATE=ready
    else PICK_REVIEW_STATE=refused; fi
    PICK_CONFIRM_COLS=
}

pick_review_finish() {
    local status=$1
    PICK_REVIEW_HOOK=1
    if [[ -n ${PICK_REVIEW_FINISH-} ]]; then
        status=0
        "$PICK_REVIEW_FINISH" "$1" || status=$?
    fi
    PICK_REVIEW_HOOK=0
    pick_review_result "$status"
}

pick_review_cancel() {
    [[ $PICK_REVIEW_STATE == running ]] || return 0
    PICK_REVIEW_HOOK=1
    PICK_REVIEW_STATE=paused
    kill -KILL "$PICK_REVIEW_PID" 2>/dev/null || :
    wait "$PICK_REVIEW_PID" 2>/dev/null || :
    PICK_REVIEW_PID=
    if [[ -n ${PICK_REVIEW_FINISH-} ]]; then "$PICK_REVIEW_FINISH" cancel || :; fi
    PICK_CONFIRM_COLS=
    PICK_REVIEW_HOOK=0
}

pick_review_read() {
    # A Bash 3.2 read -n forces VMIN=1 and can't use a subsecond timeout.
    # Give dd one decisecond, then restore nonblocking reads before decoding.
    local seq
    stty time 1 || return 1
    [[ -z $PICK_GOT_SIGNAL ]] || return 1
    pick_read_byte
    [[ -z $PICK_GOT_SIGNAL ]] || return 1
    stty time 0 || return 1
    [[ -z $PICK_GOT_SIGNAL ]] || return 1
    [[ -n $seq ]] || return 2
    PICK_PRESSED=$seq
    pick_decode_key
}

pick_review_spin() {
    local d=$PICK_REVIEW_LINE
    ((d >= 0)) && pick_inline || return 0
    PICK_REVIEW_SPIN=$(((PICK_REVIEW_SPIN + 1) % ${#PICK_SPINNER_FRAMES[@]}))
    PICK_FRAME[d]=${PICK_SPINNER_FRAMES[PICK_REVIEW_SPIN]}${PICK_CONFIRM_LINE[0]#"${PICK_SPINNER_FRAMES[0]}"}
    pick_frame_line "$d" "$((PICK_PREV_COLS - 1))"
    pick_repaint_line "$d" "$PICK_LINE"
}

pick_review_wait() {
    # While waiting, only navigation and cancellation reach the main loop.
    # Submit presses are consumed here even if the job finishes on the next tick.
    local got status
    while true; do
        if ! kill -0 "$PICK_REVIEW_PID" 2>/dev/null; then
            status=0
            PICK_REVIEW_HOOK=1
            wait "$PICK_REVIEW_PID" 2>/dev/null || status=$?
            PICK_REVIEW_PID=
            pick_review_finish "$status"
            return 2
        fi
        got=0
        pick_review_read || got=$?
        ((got != 1)) || return 1
        if ((got == 2)); then
            pick_term_size
            [[ $PICK_TROWS == "$PICK_PREV_ROWS" && $PICK_TCOLS == "$PICK_PREV_COLS" ]] || return 2
            pick_review_spin || return 1
            continue
        fi
        pick_key_action "$PICK_PRESSED"
        case $PICK_PRESSED in Esc|Backspace) pick_review_cancel; return 0 ;; esac
        case $PICK_KEY_ACTION in
            prev_tab|next_tab|leave|cancel|back) pick_review_cancel; return 0 ;;
            up|down)
                if pick_at_side_submit; then pick_review_cancel; fi
                return 0
                ;;
            left|right)
                if pick_on_submit_page; then pick_review_cancel; return 0; fi
                ;;
            toggle|edit)
                if pick_on_submit_page && { ((PICK_LAYOUT_FOCUS)) || ! pick_submit_action "$PICK_CURSOR"; }; then return 0; fi
                ;;
        esac
    done
}

pick_review_action() {
    # A bare side entry lends focus to its preview; a top page keeps its
    # actions below the last preview line, beyond the scroll boundary.
    local side=0 action=$PICK_KEY_ACTION
    if pick_at_side_submit; then side=1; fi
    if ((PICK_REVIEW_FOCUS)); then
        if [[ $PICK_PRESSED == Esc || $action == cancel ]]; then action=leave; fi
        PICK_KEY_ACTION=
        case $action in
            up)
                if ((PICK_CONFIRM_OFFSET > 0)); then PICK_CONFIRM_OFFSET=$((PICK_CONFIRM_OFFSET - 1))
                elif ((!side)); then PICK_REVIEW_FOCUS=0; PICK_KEY_ACTION=leave; fi
                ;;
            down)
                if ((PICK_CONFIRM_OFFSET < PICK_REVIEW_EDGE)); then PICK_CONFIRM_OFFSET=$((PICK_CONFIRM_OFFSET + 1))
                elif ((!side)); then PICK_REVIEW_FOCUS=0; fi
                ;;
            left) if ((side)); then PICK_REVIEW_FOCUS=0; fi ;;
            leave) PICK_REVIEW_FOCUS=0; if ((!side)); then PICK_KEY_ACTION=leave; fi ;;
            prev_tab|next_tab|back) PICK_REVIEW_FOCUS=0; PICK_KEY_ACTION=$action ;;
        esac
        return 0
    fi
    if [[ $PICK_REVIEW_STATE == paused ]]; then
        # An escape may leave the active submit tab showing. Retry only
        # when the user re-enters its page or asks to submit again.
        case $PICK_PRESSED in Esc|Backspace) return 1 ;; esac
        case $action in
            submit) ;;
            toggle|edit) ((side || PICK_LAYOUT_FOCUS)) || pick_submit_action "$PICK_CURSOR" || return 1 ;;
            right) ((side)) || return 1 ;;
            down) ((!side && PICK_LAYOUT_FOCUS)) || return 1 ;;
            *) return 1 ;;
        esac
        PICK_REVIEW_STATE=
        if ((!side && PICK_LAYOUT_FOCUS)) && [[ $action == down || $action == toggle || $action == edit ]]; then
            PICK_LAYOUT_FOCUS=0
        fi
        PICK_KEY_ACTION=
        return 0
    fi
    [[ $PICK_REVIEW_STATE != running ]] || return 1
    if ((side)) && [[ $action == right ]] && ((PICK_REVIEW_HEIGHT)); then
        PICK_REVIEW_FOCUS=1
    elif ((!side && !PICK_LAYOUT_FOCUS && !PICK_CURSOR && PICK_REVIEW_HEIGHT)) && [[ $action == up ]]; then
        PICK_REVIEW_FOCUS=1
        PICK_CONFIRM_OFFSET=$PICK_REVIEW_EDGE
    else return 1; fi
    PICK_KEY_ACTION=
}

pick_confirm_line() {
    local i n
    local -a PICK_WRAPPED=() PICK_WRAPPED_SPANS=()
    if ((${fold:-0} > 0)) && [[ -n $1 ]]; then pick_wrap "$1" "$fold" "${3-}" "${4-}"
    else PICK_WRAPPED=("$1"); PICK_WRAPPED_SPANS=("${3-}"); fi
    for i in "${!PICK_WRAPPED[@]}"; do
        n=${#PICK_CONFIRM_LINE[@]}
        PICK_CONFIRM_LINE[n]=${PICK_WRAPPED[i]}
        PICK_CONFIRM_STYLE[n]=${2-}
        PICK_CONFIRM_SPANS[n]=${PICK_WRAPPED_SPANS[i]}
    done
}

pick_confirm_note() {
    local fold=$1 prefix=$2 line
    while IFS= read -r line; do
        pick_confirm_line "$prefix$line" "$PICK_STYLE_MUTED" '' "$prefix"
    done <<< "$3"
}

pick_confirm_build() {
    # $1 = width; fills the lines with the rows that change, and those the
    # review has a note for, under the headers of their groups.
    local cols=$1 fold=${2:-0} i j k g common width indent label=0 line was
    local -a rows=() reverse path previous=() PICK_FOCUS=()
    PICK_CONFIRM_COLS=$cols
    PICK_CONFIRM_LINE=()
    PICK_CONFIRM_STYLE=()
    PICK_CONFIRM_SPANS=()
    pick_walk_group 0
    for i in "${PICK_FOCUS[@]}"; do
        [[ ${PICK_RESULT[i]} != "${PICK_CURRENT[i]}" || -n ${PICK_REVIEW_NOTE[i]-} ]] || continue
        rows[${#rows[@]}]=$i
        pick_clip "${PICK_LABEL[i]}" 9999
        width=$((PICK_WIDTH + 2 * PICK_GLEVEL[PICK_IGROUP[i]]))
        ((width <= label)) || label=$width
    done
    ((label <= cols / 2)) || label=$((cols / 2))
    if ((${#rows[@]} == 0)); then pick_confirm_line 'No changes.' "$PICK_STYLE_MUTED"; return 0; fi
    for i in "${rows[@]}"; do
        g=${PICK_IGROUP[i]}
        reverse=(); path=()
        while ((g > 0)); do
            reverse[${#reverse[@]}]=$g
            g=${PICK_GPARENT[g]}
        done
        for ((j=${#reverse[@]}-1; j>=0; j--)); do path[${#path[@]}]=${reverse[j]}; done
        common=0
        while ((common < ${#path[@]} && common < ${#previous[@]})) &&
              [[ ${path[common]} == "${previous[common]}" ]]; do
            common=$((common + 1))
        done
        if ((common == 0 && ${#PICK_CONFIRM_LINE[@]})) && [[ ${path[0]-} != "${previous[0]-}" ]]; then pick_confirm_line ''; fi
        for ((k=common; k<${#path[@]}; k++)); do
            g=${path[k]}
            [[ -n ${PICK_GLABEL[g]} ]] || continue
            printf -v indent '%*s' "$((2 * PICK_GLEVEL[g] - 2))" ''
            pick_confirm_line "$indent${PICK_GLABEL[g]}" "$PICK_STYLE_GROUP"
        done
        previous=("${path[@]}")
        printf -v indent '%*s' "$((2 * PICK_GLEVEL[PICK_IGROUP[i]]))" ''
        width=$((label - ${#indent}))
        pick_fit "${PICK_LABEL[i]}" "$width"
        if ((fold)) && [[ $PICK_FITTED != "${PICK_LABEL[i]} "* ]]; then line="$indent${PICK_LABEL[i]} "
        else line=$indent$PICK_FITTED; fi
        pick_format_value "$i" "${PICK_CURRENT[i]}"
        was=$PICK_TEXT
        if [[ ${PICK_RESULT[i]} == "${PICK_CURRENT[i]}" ]]; then pick_confirm_line "$line$was"
        else
            was="$line$was $PICK_ARROW "
            pick_format_value "$i" "${PICK_RESULT[i]}"
            pick_confirm_line "$was$PICK_TEXT" '' "${#line} MUTED ${#was} CHANGED"
        fi
        [[ -n ${PICK_REVIEW_NOTE[i]-} ]] || continue
        pick_confirm_note "$cols" "$indent  " "${PICK_REVIEW_NOTE[i]}"
    done
}

pick_review_frame() {
    # $1 = width, $2 = available preview rows (title included).
    local cols=$1 h=$2 fold=$1 total end counter= title line d
    PICK_REVIEW_HEIGHT=0
    ((h > 0)) || return 0
    if [[ $PICK_CONFIRM_COLS != "$cols" ]]; then
        case $PICK_REVIEW_STATE in
            ready) pick_confirm_build "$cols" "$cols" ;;
            *)
                PICK_CONFIRM_COLS=$cols
                PICK_CONFIRM_LINE=(); PICK_CONFIRM_STYLE=(); PICK_CONFIRM_SPANS=()
                case $PICK_REVIEW_STATE in
                    running) pick_confirm_line "${PICK_SPINNER_FRAMES[0]} Reviewing changes…" "$PICK_STYLE_MUTED" ;;
                    paused) pick_confirm_line 'Review canceled.' "$PICK_STYLE_MUTED" ;;
                    refused)
                        while IFS= read -r line; do pick_confirm_line "$line" "$PICK_STYLE_ERROR"; done <<< "${PICK_REVIEW_MESSAGE:-These values cannot be submitted.}"
                        ;;
                esac
                ;;
        esac
    fi
    ((h == 1)) || h=$((h - 1))
    total=${#PICK_CONFIRM_LINE[@]}
    ((h <= total)) || h=$total
    PICK_REVIEW_HEIGHT=$h
    PICK_REVIEW_EDGE=$((total - h))
    ((PICK_CONFIRM_OFFSET <= PICK_REVIEW_EDGE)) || PICK_CONFIRM_OFFSET=$PICK_REVIEW_EDGE
    end=$((PICK_CONFIRM_OFFSET + h))
    ((h == total)) || counter="  ($((PICK_CONFIRM_OFFSET + 1))-$end/$total)"
    if (($2 > 1)); then
        title=$PICK_CONFIRM_PROMPT
        ((!PICK_REVIEW_FOCUS)) || title="> $title"
        pick_clip "$title" "$((cols - ${#counter}))"
        pick_frame_row "$PICK_CLIPPED$counter" "$PICK_STYLE_TITLE"
    fi
    for ((d=PICK_CONFIRM_OFFSET; d<end; d++)); do
        line=${PICK_CONFIRM_LINE[d]}
        if ((d == 0)) && [[ $PICK_REVIEW_STATE == running ]]; then
            PICK_REVIEW_LINE=$frame_at
            line=${PICK_SPINNER_FRAMES[PICK_REVIEW_SPIN]}${line#"${PICK_SPINNER_FRAMES[0]}"}
        fi
        pick_frame_row "$line" "${PICK_CONFIRM_STYLE[d]}" "${PICK_CONFIRM_SPANS[d]}"
    done
}

pick_submit_frame() {
    local cols=$1 h=$2 d start=0 end=${#PICK_FOCUS[@]}
    pick_review_frame "$cols" "$((h - end))"
    if ((h == 1)); then start=$PICK_CURSOR; end=$((start + 1)); fi
    for ((d=start; d<end; d++)); do
        pick_submit_line "$d"
        pick_frame_row "$PICK_ROW" "$PICK_ROW_STYLE" "$PICK_ROW_SPANS"
    done
}

pick_buttons() {
    # $1 = focused position, then the labels; appends them to PICK_ROW and
    # PICK_ROW_SPANS, the focused one in reverse video or else in brackets.
    local at=$1 k=0 label
    shift
    for label in "$@"; do
        if ((k != at)); then label=" $label "; PICK_ROW_SPANS="$PICK_ROW_SPANS ${#PICK_ROW} PLAIN"
        else
            if [[ -n $PICK_STYLE_TAB ]]; then label=" $label "; else label="[$label]"; fi
            PICK_ROW_SPANS="$PICK_ROW_SPANS ${#PICK_ROW} TAB"
        fi
        PICK_ROW="$PICK_ROW$label"
        PICK_ROW_SPANS="$PICK_ROW_SPANS ${#PICK_ROW} PLAIN"
        PICK_ROW="$PICK_ROW "
        k=$((k + 1))
    done
}

pick_render_confirm() {
    # $1 = rows, $2 = width. The actions stay below the lines, which scroll;
    # on a short terminal the spacers, the hint, and the title give way.
    local rows=$1 cols=$2 total h d end avail title counter= show_title=0 hint_rows top=0 middle=0 bottom=0
    [[ $PICK_CONFIRM_COLS == "$cols" ]] || pick_confirm_build "$cols"
    total=${#PICK_CONFIRM_LINE[@]}
    avail=$((rows - 2))
    if ((avail > 0)); then show_title=1; avail=$((avail - 1)); fi
    hint_rows=${#PICK_HINT[@]}
    ((hint_rows <= avail)) || hint_rows=$((avail > 0 ? avail : 0))
    avail=$((avail - hint_rows))
    if ((avail > 0)); then middle=1; avail=$((avail - 1)); fi
    if ((avail > 0)); then bottom=1; avail=$((avail - 1)); fi
    if ((avail > 0)); then top=1; avail=$((avail - 1)); fi
    h=$((avail > 0 ? avail + 1 : 1))
    ((h <= total)) || h=$total
    ((PICK_CONFIRM_OFFSET <= total - h)) || PICK_CONFIRM_OFFSET=$((total - h))
    end=$((PICK_CONFIRM_OFFSET + h))
    ((h == total)) || counter="  ($((PICK_CONFIRM_OFFSET + 1))-$end/$total)"
    title=$PICK_CONFIRM_PROMPT
    pick_clip "$title" "$((cols - ${#counter}))"
    ((!show_title)) || pick_frame_row "$PICK_CLIPPED$counter" "$PICK_STYLE_TITLE"
    ((!top)) || pick_frame_row ''
    for ((d=PICK_CONFIRM_OFFSET; d<end; d++)); do
        pick_frame_row "${PICK_CONFIRM_LINE[d]}" "${PICK_CONFIRM_STYLE[d]}" "${PICK_CONFIRM_SPANS[d]}"
    done
    ((!middle)) || pick_frame_row ''
    PICK_ROW=
    PICK_ROW_SPANS=
    pick_buttons "$PICK_CONFIRM_AT" Submit Back
    pick_frame_row "$PICK_ROW" '' "$PICK_ROW_SPANS"
    ((!bottom)) || pick_frame_row ''
    for ((d=0; d<hint_rows; d++)); do pick_frame_row "${PICK_HINT[d]}" "$PICK_STYLE_MUTED"; done
}
