# Extra folders for programs. Folders that don't exist are skipped.
fish_add_path --global ~/bin ~/.local/bin ~/.cargo/bin

# No greeting, and full folder names in the prompt
set -g fish_greeting
set -g fish_prompt_pwd_dir_length 0

# Python versions
if type -q pyenv
    set -gx PYENV_ROOT ~/.pyenv
    status is-login; and pyenv init --path | source
    status is-interactive; and pyenv init - | source
end
