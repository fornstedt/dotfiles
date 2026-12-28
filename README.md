# dotfiles

My personal settings for the terminal on macOS: the [fish](https://fishshell.com) shell, Git and a few helper functions.

The repo is structured for [GNU Stow](https://www.gnu.org/software/stow/), which links the files into the home folder. The files live here, and the programs find them where they expect them. The idea comes from [Alex Pearce](https://alexpearce.me/2016/02/managing-dotfiles-with-stow/).

## Contents

Each top-level folder is a Stow package that can be installed on its own.

| Package | Files | What it is |
|---|---|---|
| `fish` | `~/.config/fish/` | Shell settings, prompt, colours, completions and functions |
| `git` | `~/.gitconfig`, `~/.gitignore_global` | Name, aliases and defaults for Git, and files to ignore in all repos |
| `macos` | `~/.screenrc` | More scrollback in `screen` |

### Fish functions

| Function | What it does |
|---|---|
| `fish_prompt` | Two-line prompt with user, host, folder and active Python environment |
| `bwh` | Bitwarden helper: find, copy, add and change tokens, and make an encrypted backup |
| `git_switch` | Changes a repo's remote from my old GitHub name (`eric1980`) to `fornstedt` |

### Git aliases

| Alias | Command |
|---|---|
| `git st`, `co`, `ci` | `status`, `checkout`, `commit` |
| `git l`, `ll` | Compact log with graph, 30 commits: this branch, or all branches |
| `git logg`, `loggg` | The same, in Git's own one-line format |

## Install on a new Mac

1. Install the programs with [Homebrew](https://brew.sh):

   ```shell
   brew install stow fish pyenv jq
   ```

   `pyenv` is optional: `config.fish` only starts it if it is installed. `bwh` needs `jq` and the [Bitwarden CLI](https://bitwarden.com/help/cli/) (`bw`).

2. Clone the repo:

   ```shell
   git clone git@github.com:fornstedt/dotfiles.git ~/.dotfiles
   ```

3. Create the fish folder **before** running Stow:

   ```shell
   mkdir -p ~/.config/fish
   ```

   Without it, Stow links the whole of `~/.config` to this repo, and every other program then stores its settings, and sometimes its secrets, in here.

4. Check what will happen, then create the links:

   ```shell
   cd ~/.dotfiles
   stow -n -v fish git macos
   stow fish git macos
   ```

   If Stow reports a conflict, the file already exists. Move it away and try again.

5. Make fish the default shell:

   ```shell
   command -v fish | sudo tee -a /etc/shells
   chsh -s "$(command -v fish)"
   ```

## Everyday use

The files are linked, so changes take effect directly. Commit them here:

```shell
cd ~/.dotfiles
git status
git add <file>
git commit
git push
```

**Add settings for another program**, for example Vim. The folder inside the package must look like the home folder:

```shell
cd ~/.dotfiles
mkdir vim
mv ~/.vimrc vim/
stow vim
```

**Remove the links** for a package with `stow -D <package>`. The files stay in the repo.

## bwh

`bwh` keeps track of tokens in Bitwarden. Run it without arguments for the full list of commands.

```shell
bwh ls automation    # find tokens by name, user, host or where they are used
bwh get authelia     # copy a token, cleared from the clipboard after 60 seconds
bwh backup           # encrypted export, copied to the backup server
```

The folder name and the backup location are set at the top of [`bwh.fish`](fish/.config/fish/functions/bwh.fish).

## Good to know

- **No secrets in this repo.** Tokens belong in Bitwarden. Add files by name rather than with `git add .`, and check `git status` before committing.
- `fish_variables` is written by fish itself and is not in the repo. Put settings that should follow along in `config.fish`, with `set -g` instead of `set -U`.
- `.gitconfig` has settings for Sourcetree, and a `[maintenance]` path that only exists on my old MacBook Pro. They do no harm on other computers.

## License

MIT, see [LICENSE](LICENSE).
