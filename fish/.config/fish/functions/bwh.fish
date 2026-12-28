# bwh - Bitwarden helper for tokens and backups.
# Install: move this file to ~/.config/fish/functions/bwh.fish
# Needs: bw, jq. Run "bwh" for the cheat sheet.

set -g __bwh_folder HomeLab
set -g __bwh_backup_host yarrow.lan
set -g __bwh_backup_dir /mnt/md0/Backup/bitwarden

function bwh --description 'Bitwarden helper: tokens and backups'
    set -l cmd $argv[1]
    set -e argv[1]
    switch "$cmd"
        case open
            __bwh_open
        case lock
            bw lock >/dev/null
            set -e BW_SESSION
            echo "Locked."
        case ls
            __bwh_ready; and __bwh_ls $argv
        case get
            __bwh_ready; and __bwh_get "$argv"
        case show
            __bwh_ready; and __bwh_show "$argv"
        case add
            __bwh_ready; and __bwh_add
        case set
            __bwh_ready; and __bwh_set "$argv"
        case backup
            __bwh_ready; and __bwh_backup
        case '' help -h --help
            __bwh_help
        case '*'
            echo "Unknown command: $cmd" >&2
            __bwh_help
            return 1
    end
end

function __bwh_help
    echo "bwh - Bitwarden helper

  bwh open          Log in if needed, unlock and sync (this window only)
  bwh lock          Lock again

  bwh ls            List everything in the $__bwh_folder folder
  bwh ls <text>     Search the whole vault: name, user, host, 'Used in'
  bwh show <name>   Show details, without the token
  bwh get <name>    Copy the token to the clipboard (cleared after 60 s)

  bwh add           Save a new token (asks for each field)
  bwh set <name>    Replace a token with a new one

  bwh backup        Encrypted export, copied to $__bwh_backup_host

Part of a name is enough if only one item matches."
end

function __bwh_open
    set -l state (bw status 2>/dev/null | jq -r .status)
    set -l key
    if test "$state" = unauthenticated
        set key (bw login --raw)
    else
        set key (bw unlock --raw)
    end
    if test -z "$key"
        echo "Not unlocked." >&2
        return 1
    end
    set -gx BW_SESSION $key
    bw sync --nointeraction >/dev/null; or echo "Warning: could not sync, using the local copy." >&2
    echo "Unlocked in this window. Run 'bwh lock' when you are done."
end

# Unlock first if this window has no session.
function __bwh_ready
    test -n "$BW_SESSION"; or __bwh_open
end

# Print the whole vault as JSON, or fail with a hint.
function __bwh_items
    bw list items --nointeraction 2>/dev/null
    if test $pipestatus[1] -ne 0
        echo "Could not read the vault. Run 'bwh open'." >&2
        return 1
    end
end

# Print the id of the one item that matches. Exact name wins over part of a name.
function __bwh_id
    set -l name "$argv[1]"
    if test -z "$name"
        echo "Which item? Give its name, or part of it." >&2
        return 1
    end
    set -l hits
    for try in 1 2
        set hits (__bwh_items | jq -r --arg q "$name" '
            ($q | ascii_downcase) as $q
            | ([.[] | select((.name | ascii_downcase) == $q)]) as $exact
            | (if ($exact | length) > 0 then $exact
               else [.[] | select(.name | ascii_downcase | contains($q))] end)
            | .[] | .id + "\t" + .name')
        test $pipestatus[1] -eq 0; or return 1
        test (count $hits) -gt 0; and break
        # Not found: it may have been added or renamed in the app.
        test $try -eq 1; and bw sync --nointeraction >/dev/null 2>&1
    end
    switch (count $hits)
        case 0
            echo "Nothing matches '$name'." >&2
            return 1
        case 1
            string split -f1 \t -- $hits[1]
        case '*'
            echo "Several items match '$name':" >&2
            for h in $hits
                echo "  "(string split -f2 \t -- $h) >&2
            end
            return 1
    end
end

function __bwh_ls
    set -l q "$argv"
    set -l folder
    if test -z "$q"
        set folder (__bwh_folder_id); or return 1
    end
    set -l rows (__bwh_items | jq -r --arg q "$q" --arg f "$folder" '
        ($q | ascii_downcase) as $q
        | [.[] | select(if $q == "" then .folderId == $f
            else ([.name, .login.username, (.fields[]? | select(.type == 0) | .value)]
                  | map(select(. != null) | ascii_downcase | contains($q)) | any) end)]
        | sort_by(.name | ascii_downcase) | .[]
        | [.name, (.login.username // "-"),
           ([.fields[]? | select(.name == "Used in") | .value] | first // "-"),
           ([.fields[]? | select(.name == "Expires") | .value] | first // "-")]
        | map(if . == "" then "-" else . end) | @tsv')
    if test (count $rows) -eq 0
        echo "Nothing found."
        return 1
    end
    printf '%s\n' NAME\tUSER\t"USED IN"\tEXPIRES $rows | column -t -s \t
end

function __bwh_folder_id
    set -l folders (bw list folders --nointeraction 2>/dev/null | string collect)
    if test -z "$folders"
        echo "Could not read the vault. Run 'bwh open'." >&2
        return 1
    end
    set -l id (printf %s $folders | jq -r --arg n $__bwh_folder '
        [.[] | select((.name | ascii_downcase) == ($n | ascii_downcase))][0].id // empty')
    if test -z "$id"
        echo "There is no folder called '$__bwh_folder' in Bitwarden." >&2
        return 1
    end
    echo $id
end

function __bwh_show
    set -l id (__bwh_id "$argv[1]"); or return 1
    bw get item $id --nointeraction | jq -r '
        "Name:     \(.name)",
        "User:     \(.login.username // "-")",
        (.fields[]? | "\(.name): \(if .type == 1 then "(hidden)" else .value end)"),
        (if .notes and .type == 1 then "Notes:    \(.notes)" else empty end),
        (if .type != 1 then "(Not a login item. Open it in the app.)" else empty end),
        "Changed:  \(.revisionDate[0:10])"'
end

function __bwh_get
    set -l id (__bwh_id "$argv[1]"); or return 1
    set -l item (bw get item $id --nointeraction | string collect)
    set -l name (printf %s $item | jq -r .name)
    if test (printf %s $item | jq -r '(.login.password // "") | length') -eq 0
        echo "'$name' has no password field. Open it in the app." >&2
        return 1
    end
    printf %s $item | jq -j .login.password | pbcopy
    # Clear the clipboard after 60 s, but only if it still holds this token.
    set -l sum (pbpaste | shasum | string collect)
    sh -c 'sleep 60; [ "$(pbpaste | shasum)" = "$1" ] && printf "" | pbcopy' _ "$sum" >/dev/null 2>&1 &
    disown
    echo "Copied: $name (cleared in 60 s)"
end

function __bwh_add
    set -l folder (__bwh_folder_id); or return 1
    read -l -P "Name (issuer - user, e.g. Home Assistant - Node-RED): " name
    if test -z "$name"
        echo "Cancelled."
        return 1
    end
    if test (__bwh_items | jq --arg n "$name" '[.[] | select((.name | ascii_downcase) == ($n | ascii_downcase))] | length') -gt 0
        echo "'$name' already exists. Use: bwh set \"$name\"" >&2
        return 1
    end
    read -l -P "User (e.g. nodered@automation.lan): " user
    read -l -P "Used in (machine: file or place): " used
    read -l -P "Regenerate at (optional): " regen
    read -l -P "Expires (optional): " expires
    read -s -l -x -P "Token (hidden): " TOKEN
    if test -z "$TOKEN"
        echo "No token given. Nothing saved."
        return 1
    end
    set -l id (bw get template item --nointeraction | jq \
        --arg n "$name" --arg u "$user" --arg f "$folder" \
        --arg w "$used" --arg r "$regen" --arg e "$expires" '
        .type = 1 | .name = $n | .folderId = $f | .notes = null
        | .login = {username: $u, password: env.TOKEN}
        | .fields = [{name: "Used in", value: $w, type: 0},
                     {name: "Regenerate at", value: $r, type: 0},
                     {name: "Expires", value: $e, type: 0}
                     | select(.value != "")]' \
        | bw encode | bw create item --nointeraction | jq -r .id)
    __bwh_verify "$id" "$name" Saved
end

function __bwh_set
    bw sync --nointeraction >/dev/null 2>&1
    set -l id (__bwh_id "$argv[1]"); or return 1
    set -l name (bw get item $id --nointeraction | jq -r 'select(.type == 1) | .name')
    if test -z "$name"
        echo "That is not a login item. Change it in the app." >&2
        return 1
    end
    echo "Replacing the token in: $name"
    read -s -l -x -P "New token (hidden, empty = cancel): " TOKEN
    if test -z "$TOKEN"
        echo "Cancelled. Nothing changed."
        return 1
    end
    bw get item $id --nointeraction | jq '.login.password = env.TOKEN' \
        | bw encode | bw edit item $id --nointeraction >/dev/null
    __bwh_verify "$id" "$name" Changed
    and echo "Remember to change it where it is used, too: bwh show \"$name\""
end

# Read the item back and compare it with $TOKEN from the caller.
function __bwh_verify
    if test -n "$argv[1]"
        and test (bw get item $argv[1] --nointeraction 2>/dev/null | jq -r '.login.password == env.TOKEN') = true
        echo "$argv[3] and checked: $argv[2]"
    else
        echo "FAILED: '$argv[2]' was not saved correctly. Check it in the app." >&2
        return 1
    end
end

function __bwh_backup
    if not bw sync --nointeraction >/dev/null
        echo "Could not sync, so the backup could be out of date. Stopped." >&2
        return 1
    end
    read -s -l -P "Export password: " pw
    read -s -l -P "Repeat it: " pw2
    if test -z "$pw"; or test "$pw" != "$pw2"
        echo "Empty, or not the same. Nothing exported." >&2
        return 1
    end
    set -l file bitwarden-(date +%Y-%m-%d-%H%M).json
    set -l dir (mktemp -d); or return 1
    set -l ok 0
    if not bw export --nointeraction --format encrypted_json --password "$pw" --output $dir/$file >/dev/null
        echo "The export failed." >&2
    else if test (jq -r '.encrypted and .passwordProtected' $dir/$file) != true
        echo "The file is not password protected. Deleted, nothing copied." >&2
    else if not ssh $__bwh_backup_host "mkdir -p $__bwh_backup_dir"; or not scp -q $dir/$file $__bwh_backup_host:$__bwh_backup_dir/
        echo "Could not copy to $__bwh_backup_host. Nothing kept." >&2
    else
        set -l here (shasum -a 256 $dir/$file | string split -f1 ' ')
        set -l there (ssh $__bwh_backup_host "sha256sum $__bwh_backup_dir/$file" | string split -f1 ' ')
        if test "$here" = "$there"
            set ok 1
        else
            echo "The copy on $__bwh_backup_host does not match. Run the backup again." >&2
        end
    end
    command rm -rf $dir
    test $ok -eq 1; or return 1
    echo "Backup done and checked: $__bwh_backup_host:$__bwh_backup_dir/$file"
end
