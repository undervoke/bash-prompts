# bash-prompts: recursive group model, display order, separators, and group jumps.
# Function definitions only; sourced in the caller shell by lib/bash-prompts.sh.

pick_group_index() {
    if [[ -z $1 && ${2:-0} == 0 ]]; then PICK_GROUP_INDEX=0; return 0; fi
    local slot PICK_INDEX_AT
    pick_id_bucket "$1"
    pick_index_lookup "$1" "${PICK_GROUP_MAP[slot]-}" PICK_GID
    PICK_GROUP_INDEX=$PICK_INDEX_AT
}

pick_group_index_add() {
    local slot
    pick_id_bucket "$1"
    PICK_GROUP_MAP[slot]+=" $2"
}

pick_resolve_group() {
    local g=$1 trail=$2 parent
    # Count cached ancestor depth too. This bound also terminates cycles
    # before they can recurse indefinitely.
    if ((trail + ${PICK_GDEPTH[g]:-1} - 1 > PICK_DEPTH_LIMIT)); then
        pick_err "group '${PICK_GID[g]}' exceeds maximum depth $PICK_DEPTH_LIMIT; check parent links"
        return 1
    fi
    [[ -z ${PICK_GDEPTH[g]+set} ]] || return 0
    parent=${PICK_GPARENT[g]}
    pick_resolve_group "$parent" "$((trail + 1))" || return 1
    PICK_GDEPTH[g]=$((PICK_GDEPTH[parent] + 1))
    PICK_GLEVEL[g]=${PICK_GLEVEL[parent]}
    [[ -z ${PICK_GLABEL[g]} ]] || PICK_GLEVEL[g]=$((PICK_GLEVEL[g] + 1))
    return 0
}

pick_link_group() {
    # Link only groups with included descendants, in first-appearance order.
    local g=$1 parent
    [[ ${PICK_GLINKED[g]:-0} != 1 ]] || return 0
    parent=${PICK_GPARENT[g]}
    pick_link_group "$parent"
    PICK_GCHILDREN[parent]="${PICK_GCHILDREN[parent]-} g$g"
    PICK_GLINKED[g]=1
}

pick_group_is_tail() {
    local id=$1 i
    for ((i=0; i<${#PICK_GROUP_TAIL[@]}; i++)); do
        [[ ${PICK_GROUP_TAIL[i]} == "$id" ]] && return 0
    done
    return 1
}

pick_walk_group() {
    # $1 = group, $2 = 1 for search matches only, $3 = 1 to include the rows
    # PICK_DEPS_HIDE hides.
    local g=$1 node child IFS=' '
    local -a tail=()
    # Tokens contain only internally generated numeric indices.
    for node in ${PICK_GCHILDREN[g]-}; do
        case $node in
            g*)
                child=${node#g}
                if [[ ${2:-0} == 1 ]] && ((!${PICK_SEARCH_COUNT[child]:-0})); then continue; fi
                if pick_group_is_tail "${PICK_GID[child]}"; then
                    tail[${#tail[@]}]=$child
                else
                    pick_walk_group "$child" "${2:-0}" "${3:-0}"
                fi
                ;;
            i*)
                [[ ${PICK_HIDDEN[${node#i}]-} != 1 ]] || continue
                [[ ${3:-0} == 1 || ${PICK_DEP_HIDDEN[${node#i}]:-0} != 1 ]] || continue
                [[ ${2:-0} != 1 || -z ${PICK_SEARCH_HIDDEN[${node#i}]-} ]] || continue
                PICK_FOCUS[${#PICK_FOCUS[@]}]=${node#i}
                ;;
        esac
    done
    for child in "${tail[@]}"; do pick_walk_group "$child" "${2:-0}" "${3:-0}"; done
    return 0
}

pick_display_row() {
    local d=${#PICK_DKIND[@]}
    PICK_DKIND[d]=$1
    PICK_DREF[d]=$2
    PICK_DGROUP[d]=$3
}

pick_group() {
    # $1 = ID, $2 = label, $3 = parent, $4 = layout. Appends a group.
    local i=${#PICK_GROUP_ID[@]}
    PICK_GROUP_ID[i]=${1-}
    PICK_GROUP_LABEL[i]=${2-${1-}}
    PICK_GROUP_PARENT[i]=${3-}
    PICK_GROUP_LAYOUT[i]=${4-}
}

pick_separator() {
    local i=${#PICK_SEPARATOR_BEFORE[@]}
    PICK_SEPARATOR_BEFORE[i]=${1-}
    PICK_SEPARATOR_LABEL[i]=${2-}
}

pick_build_focus() {
    local i g parent id s
    local -a PICK_GROUP_MAP=()
    case ${PICK_MAX_GROUP_DEPTH-} in
        ''|*[!0-9]*) pick_err 'PICK_MAX_GROUP_DEPTH must be a positive integer'; return 1 ;;
    esac
    PICK_DEPTH_LIMIT=$((10#$PICK_MAX_GROUP_DEPTH))
    if ((PICK_DEPTH_LIMIT < 1)); then
        pick_err 'PICK_MAX_GROUP_DEPTH must be a positive integer'
        return 1
    fi
    case ${PICK_GROUP_JUMP_DEPTH-} in
        ''|*[!0-9]*) pick_err 'PICK_GROUP_JUMP_DEPTH must be a positive integer'; return 1 ;;
    esac
    PICK_JUMP_DEPTH=$((10#$PICK_GROUP_JUMP_DEPTH))
    if ((PICK_JUMP_DEPTH < 1)); then
        pick_err 'PICK_GROUP_JUMP_DEPTH must be a positive integer'
        return 1
    fi

    # Node zero is the invisible root. Item arrays stay independent of the
    # display tree, so headers and separators never become selection values.
    PICK_GID=(''); PICK_GLABEL=(''); PICK_GPARENT=(-1)
    PICK_GDEPTH=(0); PICK_GLEVEL=(0)
    PICK_GCHILDREN=(''); PICK_GLINKED=(1); PICK_GROW=(-1)
    PICK_IGROUP=(); PICK_SEP_ANCHOR=()
    for ((i=0; i<${#PICK_GROUP_ID[@]}; i++)); do
        id=${PICK_GROUP_ID[i]}
        pick_group_index "$id"
        if [[ -z $id ]] || ((PICK_GROUP_INDEX >= 0)); then
            pick_err "group IDs must be nonempty and unique: '$id'"
            return 1
        fi
        g=${#PICK_GID[@]}
        PICK_GID[g]=$id
        PICK_GLABEL[g]=${PICK_GROUP_LABEL[i]-$id}
        pick_group_index_add "$id" "$g"
    done
    for ((g=1; g<${#PICK_GID[@]}; g++)); do
        parent=${PICK_GROUP_PARENT[g - 1]-}
        pick_group_index "$parent"
        if ((PICK_GROUP_INDEX < 0)); then
            pick_err "group '${PICK_GID[g]}' has unknown parent '$parent'"
            return 1
        fi
        PICK_GPARENT[g]=$PICK_GROUP_INDEX
    done
    for ((g=1; g<${#PICK_GID[@]}; g++)); do
        pick_resolve_group "$g" 1 || return 1
    done
    for ((i=0; i<${#PICK_LABEL[@]}; i++)); do
        [[ ${PICK_VALID[i]:-1} != 0 ]] || continue
        id=${PICK_GROUP[i]-}
        if ((${#PICK_GROUP_ID[@]} > 0)); then
            pick_group_index "$id"
        else
            # Flat input coalesces empty text into one unnamed group too.
            pick_group_index "$id" 1
        fi
        g=$PICK_GROUP_INDEX
        if ((g < 0)); then
            if ((${#PICK_GROUP_ID[@]} > 0)); then
                pick_err "item '${PICK_ID[i]-${PICK_LABEL[i]}}' has unknown group '$id'"
                return 1
            fi
            g=${#PICK_GID[@]}
            PICK_GID[g]=$id; PICK_GLABEL[g]=$id; PICK_GPARENT[g]=0
            PICK_GDEPTH[g]=1; PICK_GLEVEL[g]=0
            [[ -z $id ]] || PICK_GLEVEL[g]=1
            pick_group_index_add "$id" "$g"
        fi
        PICK_IGROUP[i]=$g
        pick_link_group "$g"
        PICK_GCHILDREN[g]="${PICK_GCHILDREN[g]-} i$i"
    done
    # An entry that opens a screen shows an empty page, after the entries
    # with rows among its siblings.
    for ((g=1; g<=${#PICK_GROUP_ID[@]}; g++)); do
        pick_opens "$g" || continue
        if [[ ${PICK_GLINKED[g]:-0} == 1 ]]; then
            pick_err "group '${PICK_GID[g]}' opens a screen, so it holds no items or groups"
            return 1
        fi
        pick_link_group "$g"
    done
    for ((s=0; s<${#PICK_SEPARATOR_BEFORE[@]}; s++)); do
        id=${PICK_SEPARATOR_BEFORE[s]}
        i=-1
        if [[ -n $id ]]; then
            pick_find_id_into "$id" i
            if ((i < 0)); then
                pick_err "separator refers to unknown item '$id'"
                return 1
            fi
        fi
        PICK_SEP_ANCHOR[s]=$i
    done
    pick_build_layout || return 1
    [[ $PICK_MODE == single ]] || pick_group_totals
    pick_build_rows
}

pick_opens() {
    # Whether group $1 is an entry that opens a screen: PICK_GROUP_OPENS.
    (($1)) && [[ ${PICK_GROUP_OPENS[$1 - 1]-} == 1 ]]
}

pick_focus_row() {
    # $1 = item index; focuses it, on its page. Search-hidden and
    # unfocusable rows never take the focus.
    local idx=$1 k page=${PICK_ITEM_PAGE[$1]:-$PICK_ROOT}
    [[ -z ${PICK_SEARCH_HIDDEN[idx]-} ]] || return 0
    pick_focusable "$idx" || return 0
    PICK_LAYOUT_FOCUS=0
    ((page == PICK_ROOT)) || pick_show_page "$page"
    for ((k=0; k<${#PICK_FOCUS[@]}; k++)); do
        [[ ${PICK_FOCUS[k]} != "$idx" ]] || PICK_CURSOR=$k
    done
}

pick_apart_level() {
    # $1 = root group; sets PICK_APART_LEVEL to how far below it the groups
    # lie that blank rows set apart. The only group of a tab is already
    # apart, so its children are set apart instead.
    PICK_APART_LEVEL=0
    (($1)) || return 0
    case ${PICK_GCHILDREN[$1]} in ' g'*' '*) ;; ' g'*) PICK_APART_LEVEL=1 ;; esac
}

pick_apart_key() {
    # $1 = group of a line, $2 = root group; sets PICK_APART_KEY to its
    # ancestor, or itself, PICK_APART_LEVEL below the root's children, or to
    # 0 when it lies above. A blank row goes between neighbors whose keys
    # differ.
    local g=$1 n=0
    local -a up=()
    while ((g > 0 && g != $2)); do up[n]=$g; n=$((n + 1)); g=${PICK_GPARENT[g]}; done
    PICK_APART_KEY=0
    ((n <= PICK_APART_LEVEL)) || PICK_APART_KEY=${up[n - 1 - PICK_APART_LEVEL]}
}

pick_tree_prefixes() {
    # With PICK_DEPS_TREE, sets PICK_TREE_PREFIX for the shown rows whose
    # prerequisite is shown in the same group; the last such prerequisite is
    # the parent.
    local k i j p prefix IFS=' '
    local -a shown=() parent=() last=()
    PICK_TREE_PREFIX=()
    [[ $PICK_MODE == choices && $PICK_DEPS_TREE == 1 ]] || return 0
    for i in "${PICK_FOCUS[@]}"; do ((i >= ${#PICK_LABEL[@]})) || shown[i]=1; done
    for i in "${PICK_FOCUS[@]}"; do
        ((i < ${#PICK_LABEL[@]})) || continue
        p=-1
        for j in ${PICK_DEP_ROWS[i]-}; do
            if [[ ${shown[j]-} == 1 && ${PICK_IGROUP[j]} == "${PICK_IGROUP[i]}" ]] && ((j > p)); then p=$j; fi
        done
        parent[i]=$p
        ((p < 0)) || last[p]=$i
    done
    for i in "${PICK_FOCUS[@]}"; do
        p=${parent[i]:--1}
        ((p >= 0)) || continue
        if ((last[p] == i)); then prefix=$PICK_TREE_LAST; else prefix=$PICK_TREE_BRANCH; fi
        # Each ancestor with siblings below it continues its line.
        for ((k=p; parent[k] >= 0; k=parent[k])); do
            if ((last[parent[k]] == k)); then prefix=$PICK_TREE_SPACE$prefix; else prefix=$PICK_TREE_PIPE$prefix; fi
        done
        PICK_TREE_PREFIX[i]=$prefix
    done
}

pick_build_rows() {
    local i j g k s common context level count apart=0
    local -a path=() previous=() reverse=()
    PICK_FOCUS=(); PICK_FOCUS_ROW=(); PICK_DKIND=(); PICK_DREF=(); PICK_DGROUP=()
    PICK_TREE_PREFIX=()
    PICK_SEARCH_EMPTY=-1
    if pick_on_submit_page; then
        # The action rows follow the items, as pick_layout_submit numbered
        # them. Rows that are not valid leave holes in PICK_IGROUP.
        for k in "${!PICK_IGROUP[@]}"; do ((k < ${#PICK_LABEL[@]})) || PICK_FOCUS+=("$k"); done
        [[ $PICK_MODE != choices ]] || pick_measure_values
    else
        if [[ -n ${PICK_SEARCH_COUNT[0]+set} ]] && ((!${PICK_SEARCH_COUNT[PICK_ROOT]:-0})); then
            PICK_SEARCH_EMPTY=$PICK_ROOT
            # Keep the root navigation visible; the empty view is its own page.
            if ((!PICK_ROOT && PICK_SUBMIT_GROUP >= 0)); then PICK_PATH=(0); fi
            return 0
        fi
        if [[ $PICK_MODE == choices && ${1-} != keep-width ]]; then
            pick_walk_group "$PICK_ROOT"
            pick_tree_prefixes
            pick_measure_values
        fi
        if [[ -n ${PICK_SEARCH_COUNT[0]+set} ]]; then
            PICK_FOCUS=()
            pick_walk_group "$PICK_ROOT" 1
            # The search may match only hidden rows.
            if ((!${#PICK_FOCUS[@]})); then
                PICK_SEARCH_EMPTY=$PICK_ROOT
                if ((!PICK_ROOT && PICK_SUBMIT_GROUP >= 0)); then PICK_PATH=(0); fi
                return 0
            fi
            pick_tree_prefixes
        elif [[ $PICK_MODE != choices || ${1-} == keep-width ]]; then
            pick_walk_group "$PICK_ROOT"
            pick_tree_prefixes
        fi
    fi
    pick_apart_level "$PICK_ROOT"

    # A separator precedes its item and any newly entered headers. Its
    # context is the common ancestor, so it creates no group or indentation.
    for ((k=0; k<${#PICK_FOCUS[@]}; k++)); do
        i=${PICK_FOCUS[k]}
        g=${PICK_IGROUP[i]}
        reverse=(); path=()
        while ((g > 0 && g != PICK_ROOT)); do
            reverse[${#reverse[@]}]=$g
            g=${PICK_GPARENT[g]}
        done
        for ((j=${#reverse[@]}-1; j>=0; j--)); do path[${#path[@]}]=${reverse[j]}; done
        common=0
        while ((common < ${#path[@]} && common < ${#previous[@]})) &&
              [[ ${path[common]} == "${previous[common]}" ]]; do
            common=$((common + 1))
        done
        context=$PICK_ROOT
        ((common == 0)) || context=${path[common - 1]}
        count=${#PICK_DKIND[@]}
        for ((s=0; s<${#PICK_SEP_ANCHOR[@]}; s++)); do
            [[ ${PICK_SEP_ANCHOR[s]} != "$i" ]] || pick_display_row separator "$s" "$context"
        done
        pick_apart_key "${PICK_IGROUP[i]}" "$PICK_ROOT"
        if ((k > 0 && count == ${#PICK_DKIND[@]} && PICK_APART_KEY != apart)); then
            pick_display_row blank '' "$context"
        fi
        apart=$PICK_APART_KEY
        for ((level=common; level<${#path[@]}; level++)); do
            g=${path[level]}
            [[ -n ${PICK_GLABEL[g]} ]] || continue
            PICK_GROW[g]=${#PICK_DKIND[@]}
            pick_display_row header "$g" "$g"
        done
        PICK_FOCUS_ROW[k]=${#PICK_DKIND[@]}
        pick_display_row item "$k" "${PICK_IGROUP[i]}"
        previous=("${path[@]}")
    done
    ! pick_on_submit_page || return 0
    for ((s=0; s<${#PICK_SEP_ANCHOR[@]}; s++)); do
        [[ ${PICK_SEP_ANCHOR[s]} != -1 ]] || pick_display_row separator "$s" "$PICK_ROOT"
    done
    return 0
}

pick_group_totals() {
    # Counts the included rows from the built tree, once per prompt.
    local i g
    PICK_GTOTS=()
    for i in "${!PICK_IGROUP[@]}"; do
        g=${PICK_IGROUP[i]}
        while :; do
            PICK_GTOTS[g]=$((${PICK_GTOTS[g]:-0} + 1))
            ((g > 0)) || break
            g=${PICK_GPARENT[g]}
        done
    done
}

pick_count_groups() {
    # Counts checked or changed rows per group, then adds each count to
    # its ancestors.
    PICK_COUNTS_DIRTY=0
    local i g up
    local -a sel=()
    for i in "${!PICK_IGROUP[@]}"; do
        if [[ $PICK_MODE == choices ]]; then
            [[ ${PICK_RESULT[i]} != "${PICK_CURRENT[i]}" && ${PICK_HIDDEN[i]-} != 1 ]] || continue
        else [[ ${PICK_STATE[i]:-0} == 1 ]] || continue; fi
        g=${PICK_IGROUP[i]}
        sel[g]=$((${sel[g]:-0} + 1))
    done
    PICK_GSELS=()
    for g in "${!sel[@]}"; do
        up=$g
        while :; do
            PICK_GSELS[up]=$((${PICK_GSELS[up]:-0} + sel[g]))
            ((up > 0)) || break
            up=${PICK_GPARENT[up]}
        done
    done
}

pick_ref_group() {
    # $1 = item index, $2 = structural depth; sets PICK_REFGROUP to the
    # ancestor at that depth, or -1 when the item sits above it.
    local g=${PICK_IGROUP[$1]} depth=$2
    while ((g > 0 && PICK_GDEPTH[g] > depth)); do g=${PICK_GPARENT[g]}; done
    if ((g > 0 && PICK_GDEPTH[g] == depth)); then PICK_REFGROUP=$g
    else PICK_REFGROUP=-1; fi
}

pick_jump_group() {
    # $1 = -1 for the previous group, 1 for the next. Focuses the first
    # focusable item of the adjacent group at PICK_JUMP_DEPTH. Items above
    # that depth use their display position to pick the nearest group in
    # the requested direction. Without such a group, the focus moves a page
    # of rows instead, stopping at the ends.
    local dir=$1 i ref cur=-1 last=-2 end k
    local -a refs=() starts=()
    for ((i=0; i<${#PICK_FOCUS[@]}; i++)); do
        pick_ref_group "${PICK_FOCUS[i]}" "$PICK_JUMP_DEPTH"
        ref=$PICK_REFGROUP
        if ((i == 0 || ref != last)); then
            refs[${#refs[@]}]=$ref
            starts[${#starts[@]}]=$i
            last=$ref
        fi
        if ((i == PICK_CURSOR)); then cur=$((${#refs[@]} - 1)); fi
    done
    ((cur >= 0)) || return 0
    if ((dir > 0)); then
        for ((i=cur + 1; i<${#refs[@]}; i++)); do
            ((refs[i] >= 0)) || continue
            ((i + 1 < ${#starts[@]})) && end=${starts[i + 1]} || end=${#PICK_FOCUS[@]}
            for ((k=starts[i]; k<end; k++)); do
                pick_focusable "${PICK_FOCUS[k]}" || continue
                PICK_CURSOR=$k
                return 0
            done
        done
    else
        for ((i=cur - 1; i>=0; i--)); do
            ((refs[i] >= 0)) || continue
            ((i + 1 < ${#starts[@]})) && end=${starts[i + 1]} || end=${#PICK_FOCUS[@]}
            for ((k=starts[i]; k<end; k++)); do
                pick_focusable "${PICK_FOCUS[k]}" || continue
                PICK_CURSOR=$k
                return 0
            done
        done
    fi
    pick_page_rows "$dir"
}

pick_page_grouped() {
    # 0 when the rows of the page fall in more than one place at
    # PICK_JUMP_DEPTH, one of them a group, so a jump has a destination.
    local k first=-2 grouped=0 apart=0
    for ((k=0; k<${#PICK_FOCUS[@]}; k++)); do
        pick_ref_group "${PICK_FOCUS[k]}" "$PICK_JUMP_DEPTH"
        ((PICK_REFGROUP < 0)) || grouped=1
        if ((k == 0)); then first=$PICK_REFGROUP
        elif ((PICK_REFGROUP != first)); then apart=1; fi
    done
    ((grouped && apart))
}

pick_page_rows() {
    # $1 = -1 up, 1 down; moves the focus by the rows the list shows, less
    # two, to the nearest focusable row there, without wrapping.
    local dir=$1 n=${#PICK_FOCUS[@]} page=$((PICK_VIEW_ROWS - 2)) at
    ((page >= 1)) || page=1
    at=$((PICK_CURSOR + dir * page))
    ((at >= 0)) || at=0
    ((at < n)) || at=$((n - 1))
    while ((at >= 0 && at < n)) && ! pick_focusable "${PICK_FOCUS[at]}"; do at=$((at - dir)); done
    ((at >= 0 && at < n)) && PICK_CURSOR=$at
    return 0
}
