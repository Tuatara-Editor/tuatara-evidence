window.tuataraManualText = {"01-what-evidence-is":" what evidence is a package for those who examine files that must stay untouched. it shows which files are evidence, says why, and copies them out with a log.","01-what-evidence-is#what-tuatara-does-by-itself":"1.1 what tuatara does by itself the setting *evidence-directories* names the directories that hold evidence, in your init file: (setf *evidence-directories* '(\"~/cases/*/evidence/\")) tuatara then writes nothing in those directories and opens every file in them safely. that does not depend on this package : it holds when the package is not loaded, or fails to load. how to name directories, and what the protection does not cover, is in chapter 12 of tuatara's manual, \"files you do not trust\".","01-what-evidence-is#what-the-package-adds":"1.2 what the package adds the mode line says evidence , just before the buffer's name, for a file in an evidence directory. m-x describe-evidence says whether a file or directory is evidence, and by which entry of the setting. m-x copy-from-evidence copies files out, checks each copy, and writes a log. a file that is not in an evidence directory looks and behaves as it did before.","01-what-evidence-is#seeing-that-it-works":"1.3 seeing that it works open a file in one of your evidence directories. the mode line shows evidence and safe . without the package it shows safe alone, and the file is protected just the same. the word is shown in the face mode-line-evidence , which your theme sets.","02-asking-and-copying-out":" asking, and copying out find out whether a file is evidence, and take a copy of it to work on.","02-asking-and-copying-out#is-this-evidence":"2.1 is this evidence? m-x describe-evidence answers for the entry on the cursor's line in a directory list, else for a path written at the cursor, else for the buffer's own file. the answer names the evidence directory and the entry of *evidence-directories* that marks it. a file outside every evidence directory can be another name (a hard link) of one inside. changing it would change the evidence, so tuatara refuses to write it, and the command says so. modal non-modal command what it does none m-x describe-evidence describe-evidence say whether the file or directory here is evidence, and by which entry of *evidence-directories* : a rimu list's entry on the line, a path written at point, or the buffer's file; a link is evidence when what it leads to is.","02-asking-and-copying-out#copying-files-out":"2.2 copying files out m-x copy-from-evidence copies the files marked in a directory list, or the one on the line; elsewhere, the file at the cursor or the buffer's own. it asks for the directory to copy them to, which may not itself be evidence. the copying runs in the background. the sha-256 sum of each copy is checked against that of its original. what it does not do: write over a file: when a name is taken already, nothing is copied and the name is told; copy a directory: open it and mark the files in it; follow a link in evidence, as that changes the link's time of access. copy the file it leads to, by its own path. modal non-modal command what it does none m-x copy-from-evidence copy-from-evidence copy files out of an evidence directory ( *evidence-directories* ) to a directory asked for, which may not be in one: in a rimu list the marked files, or the one on the line; elsewhere the file at point or the buffer's file, each of them in an evidence directory.","02-asking-and-copying-out#the-log":"2.3 the log beside the copies stands copied-from-evidence-date-time.log , which only you can read and nobody can change without first changing its permissions. it says when the copying was done, by which version of tuatara and into which directory. for each file it gives: the path it was copied from; its evidence directory, and the entry that names it; its size; the sha-256 of the original and of the copy. when the copying stops part of the way, by your word or by an error, the log lists the files copied, then those that were not, and why.","02-asking-and-copying-out#try-it":"2.4 try it in a terminal, make a directory of evidence and one for your work: mkdir -p ~/cases/one/evidence ~/cases/one/work and printf 'as it was given.\\n' > ~/cases/one/evidence/note.txt . name it in your init file, as chapter 1 shows, and start tuatara again. open ~/cases/one/evidence/note.txt . the mode line shows evidence . press m-x , type describe-evidence and press ret . press m-x , type copy-from-evidence , press ret and give ~/cases/one/work/ . the copy and its log are there.","03-every-command-and-setting":" every command and setting each command of evidence, to look one up by name. the table is made from the program each time this manual is made, so it never lists a command that evidence does not have. the first two columns are keys: the modal keys, which work only with modal editing on, and the non-modal keys, which work with it off too. a command with no key says m-x and its name in the second column, because you can only run it by its name. evidence has no setting of its own. the setting that names the directories, *evidence-directories* , is tuatara's, and is in chapters 12 and 22 of its manual.","03-every-command-and-setting#every-command":"3.1 every command modal non-modal command what it does none m-x copy-from-evidence copy-from-evidence copy files out of an evidence directory ( *evidence-directories* ) to a directory asked for, which may not be in one: in a rimu list the marked files, or the one on the line; elsewhere the file at point or the buffer's file, each of them in an evidence directory. none m-x describe-evidence describe-evidence say whether the file or directory here is evidence, and by which entry of *evidence-directories* : a rimu list's entry on the line, a path written at point, or the buffer's file; a link is evidence when what it leads to is."};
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
