if status --is-interactive
    if not test -S "$SSH_AUTH_SOCK"; and type -q keychain
        SHELL=fish keychain --eval --quiet -Q | source
    end
end
