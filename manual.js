window.tuataraManualText = {"01-what-evidence-is":" what evidence is a package for those who examine files that must stay untouched. it shows which files are evidence, says why, copies them out with a log, and keeps their hashes.","01-what-evidence-is#what-tuatara-does-by-itself":"1.1 what tuatara does by itself the setting *evidence-directories* names the directories that hold evidence, in your init file: (setf *evidence-directories* '(\"~/cases/*/evidence/\")) tuatara then writes nothing in those directories and opens every file in them safely. that does not depend on this package : it holds when the package is not loaded, or fails to load. how to name directories, and what the protection does not cover, is in the chapter \"files you do not trust\" of tuatara's manual.","01-what-evidence-is#what-the-package-adds":"1.2 what the package adds the mode line says evidence , just before the buffer's name, for a file in an evidence directory. m-x evidence-describe says whether a file or directory is evidence, and by which entry of the setting. m-x evidence-copy-out copies files out, checks each copy, and writes a log. m-x evidence-make-hashes keeps the sha-256 of each file in a directory beside the evidence, or in one list. m-x evidence-verify-hashes checks files against those, or against a list that came with the evidence. a file that is not in an evidence directory looks and behaves as it did before.","01-what-evidence-is#seeing-that-it-works":"1.3 seeing that it works open a file in one of your evidence directories. the mode line shows evidence and safe . without the package it shows safe alone, and the file is protected just the same. the word is shown in the face mode-line-evidence , which your theme sets.","02-asking-and-copying-out":" asking, and copying out find out whether a file is evidence, and take a copy of it to work on.","02-asking-and-copying-out#is-this-evidence":"2.1 is this evidence? m-x evidence-describe answers for the entry on the cursor's line in a directory list, else for a path written at the cursor, else for the buffer's own file. the answer names the evidence directory and the entry of *evidence-directories* that marks it. a file outside every evidence directory can be another name (a hard link) of one inside. changing it would change the evidence, so tuatara refuses to write it, and the command says so. with c-u the command shows every entry of *evidence-directories* with the directories on disk it marks, or why it is not in force. use it after changing the setting, to see that each entry marks what you meant. it goes through at most 20,000 directories for an entry with ** or a name in it, and says when there were more. modal non-modal command what it does none m-x evidence-describe evidence-describe say whether the file or directory here is evidence, and by which entry of *evidence-directories* : a rimu list's entry on the line, a path written at point, or the buffer's file; a link is evidence when what it leads to is.","02-asking-and-copying-out#copying-files-out":"2.2 copying files out m-x evidence-copy-out copies the files marked in a directory list, or the one on the line; elsewhere, the file at the cursor or the buffer's own. it asks for the directory to copy them to, which may not itself be evidence. the copying runs in the background. the sha-256 sum of each copy is checked against that of its original. what it does not do: write over a file: when a name is taken already, nothing is copied and the name is told; copy a directory: open it and mark the files in it; follow a link in evidence, as that changes the link's time of access. copy the file it leads to, by its own path. modal non-modal command what it does none m-x evidence-copy-out evidence-copy-out copy files out of an evidence directory ( *evidence-directories* ) to a directory asked for, which may not be in one: in a rimu list the marked files, or the one on the line; elsewhere the file at point or the buffer's file, each of them in an evidence directory.","02-asking-and-copying-out#the-log":"2.3 the log beside the copies stands copied-from-evidence-date-time.log , which only you can read and nobody can change without first changing its permissions. it says when the copying was done, by which version of tuatara and into which directory. for each file it gives: the path it was copied from; its evidence directory, and the entry that names it; its size; the sha-256 of the original and of the copy. when the copying stops part of the way, by your word or by an error, the log lists the files copied, then those that were not, and why.","02-asking-and-copying-out#try-it":"2.4 try it in a terminal, make a directory of evidence and one for your work: mkdir -p ~/cases/one/evidence ~/cases/one/work and printf 'as it was given.\\n' > ~/cases/one/evidence/note.txt . name it in your init file, as chapter 1 shows, and start tuatara again. open ~/cases/one/evidence/note.txt . the mode line shows evidence . press m-x , type evidence-describe and press ret . press m-x , type evidence-copy-out , press ret and give ~/cases/one/work/ . the copy and its log are there.","03-the-hashes-of-evidence":" the hashes of evidence keep the sha-256 sum of every file you were given, and show later that nothing has changed.","03-the-hashes-of-evidence#making-hash-files":"3.1 making hash files with a file of an evidence directory before you, or a directory list of one, run m-x evidence-make-hashes . each file gets a hash file of its own, in a directory beside the evidence and never in it: case/evidence/phone/a.jpg case/evidence-hashes/phone/a.jpg.sha256 a hash file is one line, the sum and the file's path from the evidence directory, as sha256sum writes it. it is read-only from the moment it is made. the work runs in the background and says how far it has come; m-x stop-job stops it, and the next run goes on from there. files reach an evidence directory by other programs, so run the command again when some were added. then it: makes the hash files that are missing; writes over none, and does not read the files that have one; names each hash file whose file is gone; names each hash file that cannot be used, and leaves it as it is. links are not followed, neither in the evidence nor among the hash files. links, pipes and devices, and files and directories that could not be read are named in the result, as is a file that changed while it was summed or was swapped for another. such a file gets no hash file, and a hash file is made in its own place or not at all: when its directory is swapped for a link meanwhile, the file is told as not summed. a full disk ends the work after 20 files in a row. when nothing can be written in one directory, its files are named and the rest are made. other drives mounted below the evidence are gone through, and the result says which.","03-the-hashes-of-evidence#a-hash-file-that-cannot-be-used":"3.1.1 a hash file that cannot be used it may be empty or cut short after a crash or a full disk, be the hash file of another file, or be a link or a directory. it is never written over, as it may be a trace of something. check the file in some other way, for example against a list or a copy. then delete the hash file yourself and run m-x evidence-make-hashes again. a directory among the hash files that cannot be read, or that is a link, stands under directories of hash files that cannot be read . which files had their hash files there cannot be told then. its files are named as not summed, and none of them as missing. a file called a and a directory beside it called a.sha256 want the same place among the hash files. only one of them gets it, and the result names the others each time. one list of the directory, below, has them all.","03-the-hashes-of-evidence#when-nothing-can-be-written-beside-the-evidence":"3.1.2 when nothing can be written beside the evidence the drive may be read-only, or the directory beside the evidence may be evidence itself. the command then asks for a directory to keep the hash files in and remembers it for that evidence directory. if you have the hash files somewhere already, name that place.","03-the-hashes-of-evidence#names":"3.1.3 names a file name may be as long as the system allows, which leaves no room for .sha256 . its hash file then has the beginning of the name, ~ and 16 digits made from the whole name. the line in it has the whole path. modal non-modal command what it does none m-x evidence-make-hashes evidence-make-hashes make a hash file for each file of the evidence directory here ( *evidence-directories* ) that has none: of the entry or the path at point, the buffer's file, or the directory listed.","03-the-hashes-of-evidence#verifying":"3.2 verifying m-x evidence-verify-hashes sums files again and compares them with their hash files. in a directory list it takes the marked files and directories, or the one on the line; elsewhere the file at the cursor or the buffer's own. to verify all the evidence, put the cursor on its directory in the list. the result opens in a buffer of its own, with the gravest first: the list is not whole only for a list tuatara wrote: its first or its last line is gone, there is more after the last, or it has not as many files as it says. changed the sum is not the one kept; both are shown. when a list gives several sums of the file, it is none of them, and all are shown. missing there is a hash file, or a line in the list, and no file. what has its name now, a link or a directory, is said too. the list contradicts itself only for a list: two sums or two sizes of one file, or a size that is wrong when the sum is right. directories of hash files that cannot be read see above. hash files that cannot be used see above. not summed the file could not be read, or changed meanwhile, so that nothing is known of it. without a hash file m-x evidence-make-hashes makes it. among the hash files, and none something you or a program put there. links, and pipes and devices named, not read. each file and each hash file is told once, under one of these, or counted as the same. the line result: has the counts, and begins with not finished when the work was stopped or failed on the way. when files of several evidence directories are verified, each is named by its whole path. a heading with very many names says how many more there are. files that are the same are only counted. c-x c-w in the result saves it beside the case. a hash file is never changed to agree with its file: a file that has changed is something to explain. modal non-modal command what it does none m-x evidence-verify-hashes evidence-verify-hashes verify files of evidence against the hash files m-x evidence-make-hashes made: in a rimu list the marked files and directories, or the one on the line; elsewhere the file at point or the buffer's file.","03-the-hashes-of-evidence#one-list-of-a-directory":"3.3 one list of a directory with c-u , m-x evidence-make-hashes writes one list instead. it asks for the directory to list, which need not be evidence, and for a directory outside it to write in, which cannot be one that holds hash files. the list is a new file, name-hashes-date-time.sha256 , read-only: # size: 48213 9f86d081884c7d659a2feaa0c55ad015a3bf4f1b2b0b822cd15d6c15b0f00a08 phone/a.jpg the lines that begin with # are comments to sha256sum . they carry the sizes, what could not be summed, and at the end how many files there are. by the first line or the last tuatara knows the list as its own, and says so when the other is gone or the count does not fit. a list that has lost both is read as any other list. anyone can check the list without tuatara: cd ~/cases/one/evidence && sha256sum -c ~/cases/one/work/evidence-hashes-20261227-141500.sha256","03-the-hashes-of-evidence#verifying-against-a-list":"3.4 verifying against a list with c-u , m-x evidence-verify-hashes asks for a list and for the directory its paths begin in. the list may be one of yours, or one that came with the evidence: sha-256, sha-1 or md5, as sha256sum , sha1sum and md5sum write them, with --tag or without, with the line ends of windows too. the result also names the files that are not in the list, and the lines that give no sum. sha-1 and md5 do not protect against a deliberate change. someone can make another file with the same sum. they show only that a file was not damaged by chance, and the result says so when a list has them. a list is text from someone else. its paths are compared with the files found in the directory, and nothing is opened because a list names it. a path that leads out of the directory, by .. or from the root, is named and not looked at. when there is a link in the place of a file or directory, a list of yours says that the file is missing, as tuatara sums no link. by a list from others it is not summed: they may have summed what the link leads to. a list too large for the memory there is, or with a line longer than 64 kb, is refused.","03-the-hashes-of-evidence#what-it-does-not-do":"3.5 what it does not do it does not say who made a hash file or a list. whoever can write in evidence-hashes/ can make new ones. keep a copy, or the sum of a list, somewhere else. it does not lock the evidence. another program can change a file after it was summed. the time of access of a file of another account may change when it is read, unless the drive is mounted read-only. links keep theirs: none is read.","03-the-hashes-of-evidence#try-it":"3.6 try it make the evidence of chapter 2's \"try it\", and open ~/cases/one/evidence/note.txt . press m-x , type evidence-make-hashes and press ret . ~/cases/one/evidence-hashes/note.txt.sha256 is there. in a terminal, change the file as another program might: echo more >> ~/cases/one/evidence/note.txt . in tuatara press m-x , type evidence-verify-hashes and press ret . the result says changed , with both sums.","04-every-command-and-setting":" every command and setting each command of evidence, to look one up by name. the table is made from the program each time this manual is made, so it never lists a command that evidence does not have. the first two columns are keys: the modal keys, which work only with modal editing on, and the non-modal keys, which work with it off too. a command with no key says m-x and its name in the second column, because you can only run it by its name. evidence has no setting of its own. the setting that names the directories, *evidence-directories* , is tuatara's, and is in chapters 12 and 22 of its manual.","04-every-command-and-setting#every-command":"4.1 every command modal non-modal command what it does none m-x evidence-copy-out evidence-copy-out copy files out of an evidence directory ( *evidence-directories* ) to a directory asked for, which may not be in one: in a rimu list the marked files, or the one on the line; elsewhere the file at point or the buffer's file, each of them in an evidence directory. none m-x evidence-describe evidence-describe say whether the file or directory here is evidence, and by which entry of *evidence-directories* : a rimu list's entry on the line, a path written at point, or the buffer's file; a link is evidence when what it leads to is. none m-x evidence-make-hashes evidence-make-hashes make a hash file for each file of the evidence directory here ( *evidence-directories* ) that has none: of the entry or the path at point, the buffer's file, or the directory listed. none m-x evidence-verify-hashes evidence-verify-hashes verify files of evidence against the hash files m-x evidence-make-hashes made: in a rimu list the marked files and directories, or the one on the line; elsewhere the file at point or the buffer's file."};
// The manual's pages: filter the contents column to the headings whose title or
// text holds what is typed in its box, and change between light and dark
// colours (the choice kept in this browser for the next page). The entry for
// the part being read is marked as the page scrolls. The text of
// every section comes before this script, in window.tuataraManualText, made
// when the manual is built. Links are left alone. No address is ever loaded.
(function () {
  var root = document.documentElement;
  var key = "tuatara-manual-theme";
  var saved = null;
  try { saved = window.localStorage.getItem(key); } catch (e) { saved = null; }
  if (saved === "light" || saved === "dark") { root.setAttribute("data-theme", saved); }

  function dark() {
    var chosen = root.getAttribute("data-theme");
    if (chosen) { return chosen === "dark"; }
    return Boolean(window.matchMedia && window.matchMedia("(prefers-color-scheme: dark)").matches);
  }

  var button = document.querySelector("button.theme");
  if (button) {
    var label = function () {
      button.textContent = dark() ? "Light" : "Dark";
      button.setAttribute("aria-label", dark() ? "Use light colours" : "Use dark colours");
    };
    button.hidden = false;
    label();
    button.addEventListener("click", function () {
      var next = dark() ? "light" : "dark";
      root.setAttribute("data-theme", next);
      try { window.localStorage.setItem(key, next); } catch (e) { /* kept for this page only */ }
      label();
    });
  }

  var nav = document.querySelector("nav.toc");
  var box = nav && nav.querySelector("input");
  if (!box) { return; }
  var texts = window.tuataraManualText || {};

  // The key of a section in the text: a chapter's page name without its
  // ending, then # and the heading's id. On the page of every chapter the
  // links are "10-directories.html#marks", on the whole manual "#10-directories--marks".
  function keyOf(href) {
    var parts = /^#?([0-9]+-[^#.]*?)(?:\.html)?(?:(?:#|--)(.*))?$/.exec(href || "");
    if (!parts) { return null; }
    return parts[2] ? parts[1] + "#" + parts[2] : parts[1];
  }

  // Show ITEM when its title or text holds WORDS, or any entry under it does.
  function show(item, words) {
    var link = item.querySelector(":scope > a");
    var title = link ? link.textContent.toLowerCase() : "";
    var text = (link && texts[keyOf(link.getAttribute("href"))]) || "";
    var hit = words === "" || title.indexOf(words) !== -1 || text.indexOf(words) !== -1;
    item.querySelectorAll(":scope > ol > li").forEach(function (inner) {
      if (show(inner, words)) { hit = true; }
    });
    item.classList.toggle("hidden", !hit);
    return hit;
  }

  box.addEventListener("input", function () {
    var words = box.value.trim().toLowerCase().replace(/\s+/g, " ");
    nav.classList.toggle("filtering", words !== "");
    nav.querySelectorAll("ol.chapters > li").forEach(function (item) { show(item, words); });
  });

  // The entry of the column for the part being read is marked, following as
  // the page is scrolled: the last heading that has reached the middle of
  // the window, and the entries it is under, so a section folded out of sight
  // leaves the section holding it marked. On the whole manual, where no chapter is marked as the one
  // shown, its chapter is unfolded too.
  var whole = !nav.querySelector("li.here");
  var here = location.pathname;
  var marks = [];
  nav.querySelectorAll("ol.chapters a").forEach(function (link) {
    var url = new URL(link.href, location.href);
    if (url.pathname !== here) { return; }
    var target = url.hash ? document.getElementById(decodeURIComponent(url.hash.slice(1)))
                          : document.querySelector("main h1");
    if (target) { marks.push({ link: link, target: target, top: 0 }); }
  });
  if (marks.length === 0) { return; }
  var marked = null;

  function measure() {
    marks.forEach(function (mark) { mark.top = mark.target.getBoundingClientRect().top + window.scrollY; });
    marks.sort(function (a, b) { return a.top - b.top; });
  }

  // Mark or unmark the entry of MARK and every entry it is under.
  function light(mark, on) {
    for (var item = mark.link.closest("li"); item && nav.contains(item); item = item.parentElement.closest("li")) {
      item.querySelector(":scope > a").classList.toggle("in-view", on);
    }
  }

  // Keep LINK in view in whichever part of the column scrolls.
  function reveal(link) {
    [nav, nav.querySelector("ol.chapters")].forEach(function (box) {
      if (!box || box.scrollHeight <= box.clientHeight) { return; }
      var outer = box.getBoundingClientRect();
      var inner = link.getBoundingClientRect();
      if (inner.top < outer.top) { box.scrollTop -= outer.top - inner.top + 24; }
      else if (inner.bottom > outer.bottom) { box.scrollTop += inner.bottom - outer.bottom + 24; }
    });
  }

  // Mark the entry of the last heading at or above the middle of the
  // window, the first when none is: a search in the measured places, the
  // page changed only when the entry is another.
  function follow() {
    var line = window.scrollY + window.innerHeight / 2;
    var low = 0, high = marks.length - 1, found = marks[0];
    while (low <= high) {
      var middle = (low + high) >> 1;
      if (marks[middle].top <= line) { found = marks[middle]; low = middle + 1; } else { high = middle - 1; }
    }
    if (found === marked) { return; }
    if (marked) { light(marked, false); }
    marked = found;
    light(marked, true);
    if (whole) {
      var chapter = marked.link.closest("ol.chapters > li");
      nav.querySelectorAll("ol.chapters > li.here").forEach(function (item) {
        if (item !== chapter) { item.classList.remove("here"); }
      });
      if (chapter) { chapter.classList.add("here"); }
    }
    reveal(marked.link);
  }

  // Measure again when pictures have loaded or the window changed size.
  function again() {
    measure();
    if (marked) { light(marked, false); }
    marked = null;
    follow();
  }

  measure();
  follow();
  window.addEventListener("scroll", follow, { passive: true });
  window.addEventListener("resize", again);
  window.addEventListener("load", again);
}());
