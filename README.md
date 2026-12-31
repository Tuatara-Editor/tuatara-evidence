# evidence

Read the manual:
[tuatara-editor.github.io/tuatara-evidence](https://tuatara-editor.github.io/tuatara-evidence/).

Files of evidence in Tuatara: shown as such, asked about, copied out with a log,
and their hashes kept and verified. One of the Tuatara project's packages, not part of the editor.

Tuatara by itself writes nothing in the directories the setting
`*evidence-directories*` names and opens the files in them safely, whether this
package is loaded or not. The chapter "Files you do not trust" of its manual
tells how to name them. The package adds:

- The mode line says `Evidence`, just before the buffer's name, for a file in
  an evidence directory.
- `M-x evidence-describe` says whether the file or directory here is evidence,
  and by which entry. With `C-u` it shows the directories each entry marks.
- `M-x evidence-copy-out` copies files out to a directory you name, checks the
  SHA-256 of each copy against its original, and writes a log beside them, which
  names those not copied too. The copies are untrusted as the evidence is and
  open safely; the log is an ordinary file. A link in evidence is not followed,
  as that changes its time of access.
- `M-x evidence-make-hashes` keeps the SHA-256 of each file in a hash file of its
  own, in `evidence-hashes/` beside `evidence/`. Run again, it adds those of new
  files and writes over none. With `C-u` it writes one list of a directory.
  `sha256sum -c` checks both.
- `M-x evidence-verify-hashes` says which files are the same, changed or missing.
  With `C-u` it verifies a directory against a list, also one of SHA-1 or MD5
  sums that came with the evidence.
- Each run of the two ends in a report of every file, with the sum read before
  and the one made now, one report for each evidence directory. It is filed,
  read-only, in `evidence-reports/` beside `evidence/`, and can be signed with
  your GnuPG key (`*evidence-sign-reports*`).

## What it needs

- Tuatara, the version the `Needs:` line of `evidence.lisp` names, or later.
- To sign reports, GnuPG and a key of yours.

## Installing it

1. Trust the key that signs the package. The package is signed, and Tuatara
   takes it only when the key is in your keyring. This is done once for all
   Tuatara-Editor packages. In a terminal, on the machine or in the container
   where Tuatara runs, fetch the key and look at it:

   ```sh
   curl -fsS https://github.com/YardQuit.gpg -o ~/yardquit.asc
   gpg --show-keys ~/yardquit.asc
   ```

   The fingerprint it shows must be this one, which gpg prints without the
   spaces:

   ```text
   9938 B239 826B 8623 8AF8 FCD8 174D 492D DF3F 6B9D
   ```

   If it is another, stop. If it is this one, import the key:

   ```sh
   gpg --import ~/yardquit.asc
   ```

   If Tuatara has already refused the package for want of the key, run
   `M-x package-update` after the import.
2. In Tuatara press `C-x C-f`, type `~/.config/tuatara/init.lisp` and press
   `RET`.
3. Add this line:

   ```lisp
   (load-package "evidence" :source "https://github.com/Tuatara-Editor/tuatara-evidence")
   ```

4. Save with `C-x C-s`, quit with `C-x C-c`, and start Tuatara again. Answer `y`
   when it asks whether to load evidence; it asks once.
5. Open a file in an evidence directory and press `M-x evidence-describe`.

## On a machine without internet

Tuatara compiles the package itself, so only fetching it needs the internet.
On a machine with internet:

```sh
git clone https://github.com/Tuatara-Editor/tuatara-evidence
git -C tuatara-evidence verify-commit HEAD
```

The second command checks who signed the last commit. It needs the key from the
installing steps in the keyring of this machine too. Copy `~/yardquit.asc` along
with the directory, to check it on the other machine the same way.

Copy the directory to the other machine, for instance to
`~/tuatara-packages/tuatara-evidence`, and name it in the init file:

```lisp
(load-package "evidence" :source "~/tuatara-packages/tuatara-evidence")
```

Carrying over the compiled files as well, so the other machine skips the
compiling, is in Tuatara's manual, chapter "Packages", "On a machine without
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
