if status --is-interactive
    ssh-add -l >/dev/null 2>&1
    if test $status -eq 2 && type -q keychain
        SHELL=fish keychain --eval --quiet -Q | source
    end
end
