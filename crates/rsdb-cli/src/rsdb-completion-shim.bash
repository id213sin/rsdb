# rsdb completion shim. Appended to the clap_complete-generated `_rsdb`
# function to add path-aware completion for push/pull/edit. Source this
# file (or the merged script printed by `rsdb completions bash`) from
# your bash startup; it overrides clap's `complete -F _rsdb rsdb`.

# Scan the entire command line for --target VAL or --target=VAL, ignoring
# the word currently under the cursor. Picks up values placed both before
# and after positional arguments.
_rsdb_target_from_words() {
    local i word next total=${#COMP_WORDS[@]}
    for (( i=2; i<total; i++ )); do
        (( i == COMP_CWORD )) && continue
        word="${COMP_WORDS[i]}"
        if [[ "$word" == --target=* ]]; then
            printf '%s' "${word#--target=}"
            return 0
        fi
        if [[ "$word" == "--target" ]]; then
            next=$((i + 1))
            (( next == COMP_CWORD )) && continue
            if (( next < total )); then
                printf '%s' "${COMP_WORDS[next]}"
                return 0
            fi
        fi
    done
}

_rsdb_complete_remote() {
    local cur="$1"
    local target raw line has_dir=0
    target="$(_rsdb_target_from_words)"
    if [[ -n "$target" ]]; then
        raw="$(rsdb __complete-path --target "$target" --partial "$cur" 2>/dev/null)" || return 0
    else
        raw="$(rsdb __complete-path --partial "$cur" 2>/dev/null)" || return 0
    fi
    while IFS= read -r line; do
        [[ -z "$line" ]] && continue
        COMPREPLY+=("$line")
        [[ "$line" == */ ]] && has_dir=1
    done <<< "$raw"
    if (( has_dir )); then
        compopt -o nospace 2>/dev/null || true
    fi
}

_rsdb_complete_local() {
    local cur="$1"
    if declare -F _filedir >/dev/null 2>&1; then
        _filedir
    else
        local IFS=$'\n'
        # shellcheck disable=SC2207
        COMPREPLY=( $(compgen -A file -- "$cur") )
        compopt -o filenames 2>/dev/null || true
    fi
}

# Count positional path arguments before COMP_CWORD, skipping the
# subcommand and any --target/--editor value pairs.
_rsdb_path_arg_count() {
    local i word skip=0 count=0
    for (( i=2; i<COMP_CWORD; i++ )); do
        word="${COMP_WORDS[i]}"
        if (( skip )); then
            skip=0
            continue
        fi
        case "$word" in
            --target|--editor)
                skip=1
                ;;
            -*)
                ;;
            *)
                ((count++))
                ;;
        esac
    done
    printf '%s' "$count"
}

_rsdb_dispatch() {
    COMPREPLY=()
    local cur prev cmd n
    cur="${COMP_WORDS[COMP_CWORD]}"
    prev="${COMP_WORDS[COMP_CWORD-1]:-}"
    cmd="${COMP_WORDS[1]:-}"

    # Defer flag value completion to the clap-generated function.
    case "$prev" in
        --target|--editor|--name|--probe-addr|--timeout-ms|--cwd|--timeout-secs|--mode|--max-bytes|--max-depth|--input-file|--encoding|--hash)
            _rsdb "$@"
            return
            ;;
    esac

    # Flag name completion → defer to clap.
    if [[ "$cur" == -* ]]; then
        _rsdb "$@"
        return
    fi

    # Path completion is keyed on positional index, not on whether $cur
    # looks absolute. Push: 1st positional = local source, all later
    # positionals = remote destination (the multi-source push case is
    # rare; users tab the destination, then type extra sources by hand).
    # Pull: inverted. This makes relative remote destinations like
    # `tmp/foo` or relative local destinations like `./out` complete
    # correctly without spelling-based heuristics.
    case "$cmd" in
        push)
            n="$(_rsdb_path_arg_count)"
            if (( n == 0 )); then
                _rsdb_complete_local "$cur"
            else
                _rsdb_complete_remote "$cur"
            fi
            return
            ;;
        pull)
            n="$(_rsdb_path_arg_count)"
            if (( n == 0 )); then
                _rsdb_complete_remote "$cur"
            else
                _rsdb_complete_local "$cur"
            fi
            return
            ;;
        edit)
            _rsdb_complete_remote "$cur"
            return
            ;;
    esac

    _rsdb "$@"
}

# clap_complete generates a `_rsdb` function for the binary. If the
# generated output ever changes that function name, fall back to
# whatever clap registered instead of replacing it with a wrapper that
# would call an undefined function on every Tab.
if declare -F _rsdb >/dev/null 2>&1; then
    complete -F _rsdb_dispatch -o bashdefault -o default rsdb
fi
