# evidence

Read the manual:
[tuatara-editor.github.io/tuatara-evidence](https://tuatara-editor.github.io/tuatara-evidence/).

Files of evidence in Tuatara: shown as such, asked about, and copied out with a
log. One of the Tuatara project's packages, not part of the editor.

Tuatara by itself writes nothing in the directories the setting
`*evidence-directories*` names and opens the files in them safely, whether this
package is loaded or not. The manual's chapter 12 tells how to name them. The
package adds:

- The mode line says `Evidence`, just before the buffer's name, for a file in
  an evidence directory.
- `M-x describe-evidence` says whether the file or directory here is evidence,
  and by which entry.
- `M-x copy-from-evidence` copies files out to a directory you name, checks the
  SHA-256 of each copy against its original, and writes a log beside them, which
  names those not copied too. A link in evidence is not followed, as that
  changes its time of access.

## What it needs

- Tuatara 0.90.77 or later.
- Nothing else.

## Installing it

1. In Tuatara press `C-x C-f`, type `~/.config/tuatara/init.lisp` and press
   `RET`.
2. Add this line:

   ```lisp
   (load-package "evidence" :source "https://github.com/Tuatara-Editor/tuatara-evidence")
   ```

3. Save with `C-x C-s`, quit with `C-x C-c`, and start Tuatara again. Answer `y`
   when it asks whether to load evidence; it asks once.
4. Open a file in an evidence directory and press `M-x describe-evidence`.

## On a machine without internet

Tuatara compiles the package itself, so only fetching it needs the internet.
On a machine with internet:

```sh
git clone https://github.com/Tuatara-Editor/tuatara-evidence
git -C tuatara-evidence verify-commit HEAD
```

The second command checks who signed the last commit.

Copy the directory to the other machine, for instance to
`~/tuatara-packages/tuatara-evidence`, and name it in the init file:

```lisp
(load-package "evidence" :source "~/tuatara-packages/tuatara-evidence")
```

Carrying over the compiled files as well, so the other machine skips the
compiling, is in Tuatara's manual, chapter 19, "On a machine without
internet".

## Licence

GPL-3.0-or-later; see `LICENSE` at the top of this repository.

## Working on it

```sh
tools/test.sh
```

runs its tests against a Tuatara source tree: `../tuatara` beside this
repository, or `../../tuatara` beside the directory it is in, unless
`TUATARA_SOURCE` names another. How a package is laid out is in Tuatara's
[HACKING.org](https://github.com/Tuatara-Editor/tuatara/blob/main/HACKING.org);
bug reports, ideas and how changes are made in
[CONTRIBUTING.md](CONTRIBUTING.md). The manual's source is in `doc/manual/`;
`tools/manual-html.sh` in a Tuatara tree, given this repository's directory,
makes its pages.
