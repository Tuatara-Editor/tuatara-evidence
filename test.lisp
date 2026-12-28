;;;; test.lisp --- The evidence package: files asked about, shown in the mode line, and copied out.
;;;; Copyright (C) 2026 Michael A Jones.  GPL-3.0-or-later; see LICENSE.

(in-package #:tuatara.tests)

(define-test evidence
  :description "The evidence package: evidence-describe, the mode line, and files copied out with a log.")

(define-test (evidence described)
  (with-invented-places (place '() "cases/1/evidence/a" "cases/1/notes" "work/")
    (sb-posix:link (place "cases/1/evidence/a") (place "work/second"))
    (setf tuatara-user:*evidence-directories* (list (place "cases/**/evidence/")))
    (loop for (name . words) in '(("cases/1/evidence/a" "Yes: " "evidence directory") ("cases/1/notes" "No: ")
                                  ("work/second" "Not said to be evidence" "another name in the evidence directory"))
          do (let ((f (run-keys (format nil "C-x C-f C-a C-k ~a RET M-x e v i d e n c e - d e s c r i b e RET"
                                        (key-string (place name)))
                                :width 700 :height 12)))
               (true (apply #'tuatara.frontend.fake:fake-frame-showing f words) "~a" name))
             ;; else a second name shows the buffer of the first, being the same file
             (kill-buffers-visiting (place "")))))

(define-test (evidence said-in-the-mode-line)
  ;; Evidence in its own face before the name, for a file in an evidence directory or a link to one, and no other
  (with-invented-places (place '() "cases/1/evidence/a.txt" "cases/1/notes.txt" "work/"
                                   ("work/link.txt" "cases/1/evidence/a.txt"))
    (setf tuatara-user:*evidence-directories* (list (place "cases/**/evidence/")))
    (flet ((signed (name)
             (prog1 (tuatara.frontend.fake:fake-frame-with
                     (run-keys (format nil "C-x C-f C-a C-k ~a RET" (key-string (place name))) :width 700 :height 12)
                     " Evidence ")
               (kill-buffers-visiting (place "")))))
      (dolist (name '("cases/1/evidence/a.txt" "work/link.txt")) (true (signed name) "~a" name))
      (false (signed "cases/1/notes.txt")))
    (true (member :mode-line-evidence (evidence::evidence-sign nil (tuatara.buffer:make-buffer
                                                                    "a" :file (place "cases/1/evidence/a.txt")))))))

(define-test (evidence copies-meeting-in-one-place-refused)
  (with-invented-places (place '() "ev/a.txt" "ev/sub/a.txt" "ev/b.pdf" "work/")
    (let ((pairs (loop for name in '("a.txt" "sub/a.txt" "b.pdf")
                       for from = (place (concatenate 'string "ev/" name))
                       collect (cons from (concatenate 'string (place "work/") (tuatara.io:native-file-name from))))))
      (true (search "a.txt would be copied to the same place more than once"
                    (evidence::copies-refusal pairs (place "work/"))))
      (false (evidence::copies-refusal (rest pairs) (place "work/")))
      (put-file (place "work/b.pdf") "there")
      (true (search "b.pdf is in" (evidence::copies-refusal (last pairs) (place "work/")))))))

(define-test (evidence copied-out-checked-and-logged)
  (with-invented-places (place '() "cases/1/evidence/a.txt" "cases/1/evidence/b.pdf" "cases/1/evidence/sub/"
                                   "work/" "out/")
    (setf tuatara-user:*evidence-directories* (list (place "cases/**/evidence/")))
    (let ((a (place "cases/1/evidence/a.txt")) (logged nil))
      (evidence::copy-files (list (cons a (place "work/a.txt"))) (place "work/") (list nil)
                            (lambda (log) (setf logged log)))
      (is string= "as found" (file-text (place "work/a.txt")))
      (is string= (place "work/") (tuatara.io:parent-path logged))
      (true (search "copied-from-evidence-" (tuatara.io:native-file-name logged)))
      (is = #o400 (logand #o777 (tuatara.io:stamp-mode (tuatara.io:path-stamp logged))))
      (let ((text (file-text logged)) (sum (tuatara.defaults::file-sha256 a)))
        (dolist (words (list (format nil "From: ~a" a) (format nil "SHA-256 of the original: ~a" sum)
                             (format nil "SHA-256 of the copy:     ~a" sum) "Size: 8 octets" "When: "
                             "Evidence directory: "))
          (true (search words text) "~a" words)))
      ;; by the command, and into evidence: refused, said
      (flet ((copy-to (directory)
               (run-keys (list (format nil "C-x C-f C-a C-k ~a RET M-x e v i d e n c e - c o p y - o u t RET ~
                                                    C-a C-k ~a RET"
                                       (key-string (place "cases/1/evidence/b.pdf")) (key-string directory))
                               :wait)
                         :width 700 :height 12)))
        (true (tuatara.frontend.fake:fake-frame-showing (copy-to (place "out/"))
                                                        "each copy's SHA-256 checked against its original"))
        (is string= "as found" (file-text (place "out/b.pdf")))
        (kill-buffers-visiting (place ""))
        (true (tuatara.frontend.fake:fake-frame-showing (copy-to (place "cases/1/evidence/sub/"))
                                                        "is an evidence directory (*evidence-directories*: "))
        (false (probe-file (place "cases/1/evidence/sub/b.pdf")))
        (kill-buffers-visiting (place ""))))))

(define-test (evidence copied-out-by-the-file-opened)
  ;; a link led out of evidence between the check and the copy: nothing copied, nothing logged as evidence
  (with-invented-places (place '() "ev/a.txt" "work/other.txt" "out/" ("work/l.txt" "ev/a.txt"))
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (let ((logged nil))
      (sb-int:encapsulate 'tuatara.defaults::copy-file-checked 'retarget
                          (lambda (function &rest arguments)
                            (sb-posix:unlink (place "work/l.txt"))
                            (sb-posix:symlink (place "work/other.txt") (place "work/l.txt"))
                            (apply function arguments)))
      (unwind-protect (fail (evidence::copy-files (list (cons (place "work/l.txt") (place "out/l.txt"))) (place "out/")
                                                  (list nil) (lambda (log) (setf logged log)))
                            'tuatara:refusal)
        (sb-int:unencapsulate 'tuatara.defaults::copy-file-checked 'retarget))
      (false (probe-file (place "out/l.txt")))
      (false logged))))

(define-test (evidence log-one-line-a-name)
  ;; a name holding a line end cannot write a line of its own in the log
  (let ((text (evidence::log-text (list (evidence::make-copied (format nil "/ev/a~%File: forged") "/out/a" 1 "0" "0"
                                                               "/ev/" "/ev/"))
                                  "/out/" 0)))
    (false (search (format nil "~%File: forged") text))
    (true (search "From: /ev/a" text))))

(define-test (evidence links-in-evidence-not-read)
  ;; a link in evidence, at the end of a path or on the way, is not followed, by the command nor by the copying: its
  ;; time of access stays; one outside that leads in is followed
  (with-invented-places (place '() "ev/a.txt" "ev/sub/b.txt" "out/" ("ev/l.txt" "ev/a.txt") ("ev/way" "ev/sub")
                                   ("in.txt" "ev/a.txt"))
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (dolist (link '("ev/l.txt" "ev/way")) (put-link-access-time-back (place link)))
    (dolist (path '("ev/l.txt" "ev/way/b.txt"))
      (true (search "is a link in evidence" (evidence::sources-refusal (list (place path)))) "~a" path)
      (fail (evidence::copy-files (list (cons (place path) (place "out/x"))) (place "out/") (list nil) #'identity)
            'tuatara:refusal))
    (dolist (link '("ev/l.txt" "ev/way")) (is = 946684800 (link-access-time (place link)) "~a" link))
    (false (evidence::sources-refusal (list (place "ev/a.txt") (place "in.txt"))))))

(define-test (evidence many-files-told-by-one-look)
  (with-invented-places (place '() "cases/1/evidence/")
    (setf tuatara-user:*evidence-directories* (list (place "cases/*/evidence/")))
    (let ((looks 0)
          (paths (loop for i below 200
                       collect (tuatara.io:native (put-file (place (format nil "cases/1/evidence/~d" i)) "x")))))
      (sb-int:encapsulate 'tuatara.defaults::take-places-look 'counted
                          (lambda (function kept) (incf looks) (funcall function kept)))
      (unwind-protect (false (evidence::sources-refusal paths))
        (sb-int:unencapsulate 'tuatara.defaults::take-places-look 'counted))
      (true (< looks 10) "~d" looks))))

(define-test (evidence log-names-those-not-copied)
  ;; the second of three cannot be read: the first is copied, and the log says which two are not and why
  (with-invented-places (place '() "ev/a" "ev/b" "ev/c" "out/")
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (sb-posix:chmod (place "ev/b") #o000)
    (let ((logged nil))
      (fail (evidence::copy-files (loop for name in '("a" "b" "c")
                                        collect (cons (place (concatenate 'string "ev/" name))
                                                      (place (concatenate 'string "out/" name))))
                                  (place "out/") (list nil) (lambda (log) (setf logged log))))
      (let ((text (file-text logged)))
        (dolist (words (list "NOT copied: 2 of 3" (place "ev/b") (place "ev/c") "ermission denied"))
          (true (search words text) "~a: ~a" words text))))))

(define-test (evidence described-on-another-machine)
  ;; not told here, and not said to be none
  (with-invented-places (place '())
    (setf tuatara-user:*evidence-directories* (list "/ssh:host:/cases/"))
    (true (search "another machine" (third (multiple-value-list (tuatara:evidence-place "/ssh:host:/cases/1/a")))))))

(define-test (evidence entry-by-a-link-in-evidence-described)
  ;; an entry whose way goes by a link in evidence: the link is named, where nothing is marked and beside what is
  (with-invented-places (place '() "ev/f" "store/ev2/f" "cases/1/evidence/f" ("ev/l" "store") ("cases/2" "ev/l"))
    (setf tuatara-user:*evidence-directories*
          (list (place "ev/") (place "ev/l/") (place "cases/*/evidence/") (place "none/")))
    (let ((words (format nil "its way goes by the link ~a, which is in evidence and is not read: name where it leads ~
                              by its own path"
                         (tuatara:abbreviated-path (place "ev/l")))))
      (flet ((directories (count &rest names)
               (format nil "~a~{~%    ~a~}" count
                       (loop for name in names collect (tuatara:abbreviated-path (place name))))))
        (is equal (list (directories "1 directory" "ev/")
                        words
                        (directories (format nil "1 directory; ~a" words) "cases/1/evidence/")
                        "matches nothing")
            (mapcar #'evidence::entry-words (tuatara:evidence-entries)))))))

(define-test (evidence entries-described)
  ;; C-u M-x evidence-describe: each entry with the directories it marks, a link not followed, one that cannot be read
  ;; and one whose expression is given up on said for itself alone
  (with-invented-places (place '() "cases/1/evidence/a" "cases/2/evidence/" "deep/x/y/evidence/evidence/" "work/"
                                   ("deep/link" "cases"))
    (setf tuatara-user:*evidence-directories*
          (list (place "cases/*/evidence/") (place "deep/**/evidence/") (place "none/*/x/") "~nobody/x/"
                "/ssh:kiwi:/cases/" (place "work/")))
    (flet ((found (n) (multiple-value-list (evidence::entry-directories (nth n (tuatara:evidence-entries))))))
      (is equal (list (list (place "cases/1/evidence/") (place "cases/2/evidence/")) t) (found 0))
      ;; what is in a directory it marks is not looked through
      (is equal (list (list (place "deep/x/y/evidence/")) t) (found 1))
      (is equal '(() t) (found 2))
      (let ((evidence::*looked-through-most* 2)) (false (second (found 1)))))
    (let ((text (evidence::entries-text)))
      (dolist (words '("6 entries" "2 directories" "1 directory; a link it matches counts" "matches nothing"
                       "cannot be read, every file evidence" "on another machine"))
        (true (search words text) "~a" words)))
    (true (tuatara.frontend.fake:fake-frame-showing
           (run-keys '("C-u M-x e v i d e n c e - d e s c r i b e RET" :wait) :width 200 :height 30)
           "Evidence directories: 6 entries"))
    ;; the drive of another machine is not entered
    (is equal (list (list (place "cases/2/evidence/")) t)
        (multiple-value-list
         (evidence::entry-directories
          (list :kind :pattern :places (list (place "cases/"))
                :marks (lambda (directory)
                         (cond ((string= directory (place "cases/1/")) :far)
                               ((uiop:string-suffix-p directory "/evidence/") :marked)))))))
    (is equal "what it marks cannot be told: too long"
        (evidence::entry-words (list :kind :pattern :places (list (place ""))
                                     :marks (lambda (place) (declare (ignore place)) (tuatara:refuse "too long")))))
    (setf tuatara-user:*evidence-directories* '())
    (true (search "none (off)" (evidence::entries-text)))))

;;; Hash files and lists

(defparameter *found-sum* (tuatara:octets-sha256 (tuatara.text:string-octets "as found"))
  "The SHA-256 of what WITH-INVENTED-PLACES puts in a file.")

(defun hashed (work &rest arguments)
  "What a job of WORK, called with it and ARGUMENTS, found: a function of a kind giving
the names it found of it, how many as a second value; and the job. One stopped
ends there."
  (let* ((job (evidence::make-hashing :title "Tested")) (tuatara.runtime::*job* job))
    (handler-case (apply work job arguments)
      (tuatara.runtime::job-stopped () nil))
    (values (lambda (kind)
              (let ((pile (gethash kind (evidence::hashing-outcomes job))))
                (values (sort (mapcar (lambda (text) (subseq text 2 (position #\Newline text)))
                                      (and pile (evidence::pile-texts pile)))
                              #'string<)
                        (evidence::counted job kind))))
            job)))

(defun checked-by-sha256sum (directory file &rest options)
  "What sha256sum -c says of the list FILE in DIRECTORY, with OPTIONS, and its exit
code."
  (multiple-value-bind (output errors code)
      (uiop:run-program (list* "sh" "-c" "cd \"$0\" && sha256sum -c \"$@\"" directory (append options (list file)))
                        :output :string :error-output :output :ignore-error-status t)
    (declare (ignore errors))
    (values output code)))

(defun hash-files-checked (top)
  "The exit code of sha256sum -c for all the hash files beside the directory TOP at
once."
  (nth-value 2 (uiop:run-program
                (list "sh" "-c" "cd \"$0\" && find \"../$1-hashes\" -name '*.sha256' -exec cat {} + | sha256sum -c"
                      top (tuatara:native-file-name top))
                :ignore-error-status t)))

(defun all-times (paths)
  "The access, change and modification times and permissions of what is at PATHS, a
link as itself, as one text; read by looking at each, which changes none."
  (uiop:run-program (list* "stat" "-c" "%n %x %z %y %a" paths) :output :string))

(defun call-then-remove (directories function)
  "Call FUNCTION, then remove DIRECTORIES, invented ones holding names that are no
UTF-8, which the removal of the invented places cannot read."
  (unwind-protect (funcall function)
    (uiop:run-program (list* "rm" "-rf" "--" directories))))

(define-test (evidence sum-lines-as-sha256sum-has-them)
  ;; written as sha256sum writes them, and read back, by the program itself
  (with-invented-places (place '() "work/")
    (let ((names (list "plain" "a b" "*star" " space" "back\\slash" (format nil "new~%line")
                       (format nil "cr~c" #\Return)
                       (format nil "raw~a" (code-char #xDCFF)) "é")))
      (dolist (name '("plain" "a b" "*star" " space" "back\\slash"))
        (tuatara:write-new-file (place name) "as found")
        (is string= (string-right-trim '(#\Newline)
                                       (uiop:run-program (list "sh" "-c" "cd \"$0\" && sha256sum -- \"$1\""
                                                               (place "") name)
                                                         :output :string))
            (evidence::sum-line *found-sum* name)))
      (dolist (name (cons "-" names))
        (is equal (list :sha256 *found-sum* (if (string= name "-") "./-" name))
            (multiple-value-list (evidence::read-sum-line (evidence::sum-line *found-sum* name)))
            "~s" name))))
  (let ((sha1 (make-string 40 :initial-element #\a)) (md5 (make-string 32 :initial-element #\B)))
    (loop for (line . read) in `((,(format nil "SHA256 (a (1) = b) = ~a" *found-sum*) :sha256 ,*found-sum* "a (1) = b")
                                 (,(format nil "\\SHA1 (a\\nb) = ~a" sha1) :sha1 ,sha1 ,(format nil "a~%b"))
                                 (,(format nil "MD5(x)= ~a" md5) :md5 ,(string-downcase md5) "x")
                                 (,(format nil "SHA2-256(x)= ~a~c" *found-sum* #\Return) :sha256 ,*found-sum* "x")
                                 (,(format nil "~a *x" md5) :md5 ,(string-downcase md5) "x")
                                 ;; no line of these: another digest's word or length, a stray backslash, no name
                                 (,(format nil "SHA1 (x) = ~a" md5) nil)
                                 (,(format nil "SHA512 (x) = ~a" *found-sum*) nil)
                                 (,(format nil "\\~a  a\\qb" sha1) nil) (,(format nil "\\~a  a\\" sha1) nil)
                                 (,(format nil "~a  " sha1) nil) (,sha1 nil) ("" nil) ("\\" nil) ("()" nil) (")=(" nil)
                                 (,(format nil "~a x" sha1) nil) ("hello  world" nil))
          do (is equal read (multiple-value-list (evidence::read-sum-line line)) "~s" line))))

(define-test (evidence names-of-a-list-stay-below)
  (loop for (name expected) in '(("a" "a") ("./a/b" "a/b") ("a//b/./c" "a/b/c") (".hidden" ".hidden") ("a/.b" "a/.b")
                                 ("/ev/a" "a") ("/ev//a" "a") ("/other/a" nil) ("/ev/../a" nil) ("../a" nil) (".." nil)
                                 ("a/../../b" nil) ("a/.." nil) ("." nil) ("/ev/" nil) ("" nil)
                                 ("..a" "..a") ("/evil" nil))
        do (is equal expected (evidence::path-below name "/ev/") "~s" name)))

(define-test (evidence hash-files-made-once)
  ;; each file its own beside the evidence, read-only, checked by sha256sum all at once; the evidence as it was, its
  ;; access times too; again: the new alone, none written over, those gone named
  (with-invented-places (place '() "ev/a.jpg" "ev/phone/b.jpg" "ev/phone/deep/c" "ev/gone/d" ("ev/link" "ev/a.jpg")
                                   ("ev/way" "ev/phone") "ev/empty/")
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (sb-posix:mkfifo (place "ev/pipe") #o600)
    ;; read long ago, so that a reading now would show
    (let* ((all (mapcar #'place '("ev/pipe" "ev/a.jpg" "ev/phone/b.jpg" "ev/phone/deep/c" "ev/link" "ev/way"
                                  "ev/phone/deep/" "ev/phone/" "ev/empty/" "ev/")))
           (top (place "ev/")) (hashes (evidence::hashes-made top))
           (before (progn (uiop:run-program (list* "touch" "-h" "-a" "-d" "2001-01-01" all)) (all-times all))))
      (is string= (place "ev-hashes/") hashes)
      (let ((found (hashed 'evidence::make-hash-files top hashes)))
        (is equal '(() 4) (multiple-value-list (funcall found :made)))
        (is equal '("link" "way") (funcall found :link))
        (is equal '("pipe") (funcall found :other)))
      (is string= before (all-times all))
      (is string= (format nil "~a  phone/b.jpg~%" *found-sum*) (file-text (place "ev-hashes/phone/b.jpg.sha256")))
      (is = #o400 (logand #o777 (tuatara.io:stamp-mode (tuatara.io:path-stamp (place "ev-hashes/a.jpg.sha256")))))
      (false (probe-file (place "ev-hashes/empty/")))
      (is = 0 (hash-files-checked top))
      ;; changed, added, gone, a hash file cut short and one of another file
      (put-file (place "ev/a.jpg") "changed")
      (put-file (place "ev/new") "as found")
      (put-file (place "ev/phone/cut") "as found")
      (put-file (place "ev-hashes/phone/cut.sha256") (format nil "~a  phone/cut" *found-sum*))
      (put-file (place "ev/phone/other") "as found")
      (put-file (place "ev-hashes/phone/other.sha256") (format nil "~a  a.jpg~%" *found-sum*))
      (sb-posix:unlink (place "ev/gone/d"))
      (sb-posix:rmdir (place "ev/gone"))
      (let ((found (hashed 'evidence::make-hash-files top hashes)))
        (is = 1 (nth-value 1 (funcall found :made)))
        (is = 3 (nth-value 1 (funcall found :there)))
        (is equal '("phone/cut" "phone/other") (funcall found :cut))
        (is equal '("gone/d") (funcall found :missing)))
      (is string= (format nil "~a  a.jpg~%" *found-sum*) (file-text (place "ev-hashes/a.jpg.sha256")))
      (multiple-value-bind (found job)
          (hashed 'evidence::verify-hash-files (list (list top hashes "")))
        (is equal '("a.jpg") (funcall found :changed))
        (is = 3 (nth-value 1 (funcall found :same)))
        (is equal '("gone/d") (funcall found :missing))
        (is equal '("phone/cut" "phone/other") (funcall found :cut))
        (let ((text (evidence::result-text job)))
          (dolist (words (list "CHANGED: the sum is not the one kept (1)" (format nil "kept: ~a" *found-sum*)
                               (format nil "now:  ~a" (tuatara:file-sha256 (place "ev/a.jpg"))) "it is cut short"
                               "Links, not followed (2)"))
            (true (search words text) "~a" words))))
      ;; one added since
      (put-file (place "ev/phone/late") "as found")
      (is equal '("phone/late") (funcall (hashed 'evidence::verify-hash-files (list (list top hashes ""))) :bare))
      (sb-posix:unlink (place "ev/phone/late"))
      ;; a part: one file, one directory
      (is = 1 (nth-value 1 (funcall (hashed 'evidence::verify-hash-files (list (list top hashes "new"))) :same)))
      (is = 2 (nth-value 1 (funcall (hashed 'evidence::verify-hash-files (list (list top hashes "phone/"))) :same))))))

(define-test (evidence hash-files-of-odd-names)
  ;; a name with no room for .sha256, two of those alike but at their ends, line ends and backslashes, raw octets
  (with-invented-places (place '() "ev/")
    (let* ((long (make-string 254 :initial-element #\x))
           (names (list (concatenate 'string long "1") (concatenate 'string long "2") (subseq long 0 248)
                        (subseq long 0 249) (format nil "two~%lines") "back\\slash" "-" "[a]*?"
                        (format nil "raw~a" (code-char #xDCFF))))
           (top (place "ev/")) (hashes (place "ev-hashes/")))
      (call-then-remove
       (list top hashes)
       (lambda ()
         (dolist (name names) (tuatara:write-new-file (concatenate 'string top name) "as found"))
         (setf tuatara-user:*evidence-directories* (list top))
         (is = 9 (nth-value 1 (funcall (hashed 'evidence::make-hash-files top hashes) :made)))
         (is = 9 (length (tuatara:directory-entries hashes)))
         (is = 0 (nth-value 1 (funcall (hashed 'evidence::make-hash-files top hashes) :missing)))
         (is = 9 (nth-value 1 (funcall (hashed 'evidence::verify-hash-files (list (list top hashes ""))) :same)))
         (is = 0 (hash-files-checked top))
         (sb-posix:unlink (concatenate 'string top (first names)))
         (is equal (list (first names)) (funcall (hashed 'evidence::make-hash-files top hashes) :missing)))))))

(define-test (evidence hash-files-not-by-a-link)
  ;; a link among the hash files leads no writing elsewhere; one put where a directory of evidence was is not followed
  (with-invented-places (place '() "ev/phone/a" "ev/kept/b" "out/" "ev-hashes/" ("ev-hashes/phone" "out"))
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (let ((top (place "ev/")) (hashes (place "ev-hashes/")))
      (let ((found (hashed 'evidence::make-hash-files top hashes)))
        (is equal '("phone/a") (funcall found :failed))
        (is equal (list (place "ev-hashes/phone/")) (funcall found :shut)))
      (false (tuatara:directory-entries (place "out/")))
      (rename-file (place "ev/kept") (place "moved"))
      (sb-posix:symlink (place "moved") (place "ev/kept"))
      (is equal '("kept/b") (funcall (hashed 'evidence::make-hash-files top hashes) :missing)))))

(define-test (evidence file-that-changes-or-cannot-be-read-told)
  (with-invented-places (place '() "ev/a" "ev/shut" "ev/dir/b" "ev/z")
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (sb-posix:chmod (place "ev/shut") 0)
    (sb-posix:chmod (place "ev/dir") 0)
    (sb-int:encapsulate 'tuatara.defaults::sum-source 'changing
                        (lambda (function &rest arguments)
                          (multiple-value-prog1 (apply function arguments)
                            (put-file (place "ev/a") (tuatara:random-name)))))
    (unwind-protect
         (multiple-value-bind (found job) (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
           (is equal '("a" "dir/" "shut") (funcall found :failed))
           (is = 1 (nth-value 1 (funcall found :made)))
           (true (search "changed while being summed" (evidence::result-text job)))
           (false (probe-file (place "ev-hashes/a.sha256"))))
      (sb-int:unencapsulate 'tuatara.defaults::sum-source 'changing)
      (sb-posix:chmod (place "ev/dir") #o700))))

(define-test (evidence list-written-and-verified)
  ;; one list, its sizes in comments: checked by sha256sum and by its own command; cut short at a line's end it is told
  (with-invented-places (place '() "ev/a" "ev/sub/b" "ev/sub/c" ("ev/link" "ev/a") "work/")
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (put-file (place (format nil "ev/two~%lines")) "as found")
    (let* ((top (place "ev/"))
           (list (evidence::hashing-written (nth-value 1 (hashed 'evidence::write-list top (place "work/")))))
           (text (file-text list)))
      (is = 0 (nth-value 1 (checked-by-sha256sum top list "--strict" "--warn")))
      (dolist (words (list (format nil "# size: 8~%~a  a~%" *found-sum*) "# not summed: link: a link, not followed"
                           (format nil "~%# End: 4 files, 32 octets")))
        (true (search words text) "~a" words))
      (is = #o400 (logand #o777 (tuatara.io:stamp-mode (tuatara.io:path-stamp list))))
      (is = 4 (nth-value 1 (funcall (hashed 'evidence::verify-list list top) :same)))
      ;; one line taken out of it
      (put-file (place "work/less") (let ((at (search "# size" text)))
                                      (concatenate 'string (subseq text 0 at)
                                                   (subseq text (search "# size" text :start2 (1+ at))))))
      (true (search "THE LIST IS NOT AS WRITTEN: it ends by saying 4 files, and has 3"
                    (evidence::result-text (nth-value 1 (hashed 'evidence::verify-list (place "work/less") top)))))
      (put-file (place "ev/a") "longer now")
      (put-file (place "ev/sub/new") "x")
      (sb-posix:unlink (place "ev/sub/c"))
      (multiple-value-bind (found job) (hashed 'evidence::verify-list list top)
        (is equal '("a") (funcall found :changed))
        (is equal '("sub/new") (funcall found :unlisted))
        (is equal '("sub/c") (funcall found :missing))
        (is equal '("link") (funcall found :link))
        (is = 2 (nth-value 1 (funcall found :same)))
        (true (search "its size was 8 octets, and is 10" (evidence::result-text job)))
        (false (search "CUT SHORT" (evidence::result-text job))))
      (let ((cut (place "work/cut")))
        (put-file cut (subseq text 0 (search "# End" text)))
        (true (search "THE LIST IS CUT SHORT"
                      (evidence::result-text (nth-value 1 (hashed 'evidence::verify-list cut top)))))
        (sb-posix:unlink cut)
        (put-file cut (concatenate 'string (subseq text 0 (search "# size" text)) (subseq text (search "# End" text))))
        (fail (hashed 'evidence::verify-list cut top) 'tuatara:refusal)))))

(define-test (evidence list-that-came-with-the-evidence)
  ;; MD5 and SHA-1 with --tag, one path in both; Windows' line ends; what leads out is looked at by no path of the list
  (with-invented-places (place '() "ev/a" "ev/b" "ev/sub/c" ("ev/way" "out") "out/secret")
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (flet ((sums (&rest command)
             (uiop:run-program (list* "sh" "-c" "cd \"$0\" && \"$@\"" (place "ev/") command) :output :string)))
      (let* ((top (place "ev/"))
             (sum (subseq (sums "sha256sum" "a") 0 64))
             (list (put-file (place "ev/list.txt")
                             (format nil "~c~a~a~a  ./sub/c~c~%~a  ../out/secret~%~a  ~a~%~a  way/secret~%~
                                          ~a  ~a~%~a  way~%nonsense~%"
                                     (code-char #xFEFF) (sums "md5sum" "--tag" "a" "b") (sums "sha1sum" "a") sum
                                     #\Return sum sum (place "out/secret") sum sum (place "ev/b") sum)))
             (opened '()))
        (sb-int:encapsulate 'tuatara.io::open-for-reading 'noted
                            (lambda (function path &rest arguments)
                              (push (tuatara:native path) opened)
                              (apply function path arguments)))
        (unwind-protect
             (multiple-value-bind (found job) (hashed 'evidence::verify-list (tuatara:native list) top)
               (is = 3 (nth-value 1 (funcall found :same)))
               ;; a long path is shown by its beginning
               (is equal (sort (list "../out/secret" (evidence::shorten (place "out/secret"))) #'string<)
                   (funcall found :out))
               ;; below a link: said not to have been read, not to be missing
               (is equal '("way" "way/secret") (funcall found :failed))
               (is equal '("nonsense") (funcall found :odd))
               (true (search (format nil "way~%    a link is there, which is not followed")
                             (evidence::result-text job)))
               (is equal '("list.txt") (funcall found :unlisted))
               (is equal '() (funcall found :missing))
               (true (search "MD5 and SHA-1: these sums show" (evidence::result-text job))))
          (sb-int:unencapsulate 'tuatara.io::open-for-reading 'noted))
        (false (find-if (lambda (path) (search "secret" path)) opened))
        (put-file (place "ev/b") "changed")
        (is equal '("b") (funcall (hashed 'evidence::verify-list (tuatara:native list) top) :changed))
        ;; a line past the longest, and a list of no sums
        (put-file (place "long") (make-string 70000 :initial-element #\a))
        (fail (hashed 'evidence::verify-list (place "long") top) 'tuatara:file-system-error)
        (put-file (place "none") "nothing here")
        (fail (hashed 'evidence::verify-list (place "none") top) 'tuatara:refusal)))))

(define-test (evidence result-one-line-a-name)
  (let ((job (evidence::make-hashing :title "Tested")))
    (evidence::settle job (format nil "a~%Result: all the same")
                      (lambda () (values :changed (list (format nil "kept~%Result: forged")))))
    (false (search (format nil "~%Result: all the same") (evidence::result-text job)))
    (false (search (format nil "~%Result: forged") (evidence::result-text job)))
    ;; the names in its first lines too
    (setf (evidence::hashing-facts job) (list (format nil "Evidence directory: /a~%Result: forged/")))
    (push (format nil "b~%Result: forged/") (evidence::hashing-drives job))
    (setf (evidence::hashing-ending job) (format nil "c~%Result: forged"))
    (false (search (format nil "~%Result: forged") (evidence::result-text job)))
    (is string= (format nil "~a..." (make-string 200 :initial-element #\x))
        (evidence::shorten (make-string 201 :initial-element #\x)))
    (is = 200 (length (evidence::shorten (make-string 200 :initial-element #\x))))
    (let ((evidence::*named-most* 2))
      (dotimes (i 5) (evidence::settle job (format nil "~d" i) (lambda () :missing)))
      (true (search "and 3 more, not named here" (evidence::result-text job))))))

(define-test (evidence hash-directory-asked-for-and-remembered)
  ;; nothing can be written beside the evidence, or that is evidence itself: a directory is asked for once and used
  ;; from then on; one of other evidence is refused
  (with-invented-places (place '() "drive/ev/a" "drive/other/b" "cases/ev/c" "keep/")
    (setf tuatara-user:*evidence-directories* (list (place "drive/ev/") (place "drive/other/") (place "cases/")))
    (sb-posix:chmod (place "drive") #o500)
    (unwind-protect
         (progn
           (is string= (place "cases-hashes/") (evidence::hashes-made (place "cases/")))
           (false (evidence::hashes-made (place "drive/ev/")))
           (let ((f (run-keys (list (format nil "C-x C-f C-a C-k ~a RET M-x ~a RET" (key-string (place "drive/ev/a"))
                                            (key-string "evidence-make-hashes"))
                                    :wait (format nil "C-a C-k ~a RET" (key-string (place "keep/ev"))) :wait)
                              :width 240 :height 30)))
             (true (tuatara.frontend.fake:fake-frame-showing f "Keep the hash files in directory:"))
             (true (tuatara.frontend.fake:fake-frame-showing f "Hash files made: 1 hash files made")))
           (kill-buffers-visiting (place ""))
           (is string= (format nil "~a  a~%" *found-sum*) (file-text (place "keep/ev/a.sha256")))
           (is string= (place "keep/ev/") (evidence::hashes-made (place "drive/ev/")))
           (is string= (place "keep/ev/") (evidence::hashes-kept (place "drive/ev/")))
           (true (search "holds the hash files of"
                         (evidence::hashes-refusal (place "keep/ev/") (place "drive/other/"))))
           (true (search "evidence directory" (evidence::hashes-refusal (place "cases/x/") (place "drive/other/"))))
           (is equal '(nil t) (multiple-value-list (evidence::hashes-refusal (place "keep/") (place "drive/other/")))))
      (sb-posix:chmod (place "drive") #o700))))

(define-test (evidence hashes-made-and-verified-by-their-commands)
  (with-invented-places (place '() "ev/a" "ev/sub/b" "work/" "plain")
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (flet ((ran (path command &rest then)
             (prog1 (run-keys (list* (format nil "C-x C-f C-a C-k ~a RET ~a RET" (key-string (place path)) command)
                                     :wait then)
                              :width 240 :height 30)
               (kill-buffers-visiting (place ""))))
           (shown (f &rest words) (true (apply #'tuatara.frontend.fake:fake-frame-showing f words) "~a" words)))
      (let ((make (format nil "M-x ~a" (key-string "evidence-make-hashes")))
            (verify (format nil "M-x ~a" (key-string "evidence-verify-hashes"))))
        (shown (ran "ev/a" verify) "it has no hash files yet")
        (shown (ran "plain" verify) "it is in no evidence directory")
        (shown (ran "plain" make) "No hash files made: " "it is in no evidence directory")
        (shown (ran "ev/a" make) "Hash files made: 2 hash files made")
        (shown (ran "ev/a" verify) "Verified against hash files: 1 the same")
        ;; one list, outside the directory, and verified; the result kept
        (shown (ran "ev/a" (format nil "C-u ~a" make) "RET"
                    (format nil "C-a C-k ~a RET" (key-string (place "work/"))) :wait)
               "List of hashes written: 2 listed; the list is ")
        (let ((list (first (mapcar #'first (tuatara:directory-entries (place "work/"))))))
          (true (search "ev-hashes-" list))
          (put-file (place "ev/a") "changed")
          (shown (ran "ev/sub/b" (format nil "C-u ~a" verify)
                      (format nil "C-a C-k ~a RET" (key-string (place (concatenate 'string "work/" list)))) "RET" :wait
                      (format nil "C-x o C-x C-w C-a C-k ~a RET" (key-string (place "work/result"))) :wait)
                 "Verified against a list: 1 CHANGED, 1 the same")
          (true (search (format nil "CHANGED: the sum is not the one kept (1)~%  a")
                        (file-text (place "work/result")))))
        (shown (ran "ev/a" (format nil "C-u ~a" make) (format nil "C-a C-k ~a RET" (key-string (place "")))
                    (format nil "C-a C-k ~a RET" (key-string (place "work/"))) :wait)
               "is in the directory listed")))))

(defmacro with-each-call ((name function arguments) form &body body)
  "Run BODY with FORM evaluated for each call of the function NAME, FUNCTION and
ARGUMENTS bound to it and what it was given."
  `(progn
     (sb-int:encapsulate ',name 'each-call (lambda (,function &rest ,arguments) ,form))
     (unwind-protect (progn ,@body) (sb-int:unencapsulate ',name 'each-call))))

(defun names-in (directory)
  "The names in DIRECTORY, in order."
  (sort (mapcar #'first (tuatara:directory-entries directory)) #'string<))

(define-test (evidence hashes-of-nothing-and-of-empty-files)
  ;; no file at all, then one of no octets; the progress ends at the whole of what was to do
  (with-invented-places (place '() "ev/" "work/")
    (let ((top (place "ev/")) (hashes (place "ev-hashes/")))
      (is string= "no file found" (evidence::result-words (nth-value 1 (hashed 'evidence::make-hash-files top hashes))))
      (is string= "no file found"
          (evidence::result-words (nth-value 1 (hashed 'evidence::verify-hash-files (list (list top hashes ""))))))
      (let ((list (evidence::hashing-written (nth-value 1 (hashed 'evidence::write-list top (place "work/"))))))
        (true (search "# End: 0 files, 0 octets" (file-text list)))
        (fail (hashed 'evidence::verify-list list top) 'tuatara:refusal))
      (put-file (place "ev/empty") "")
      (put-file (place "ev/full") "as found")
      (flet ((all-done (kind work &rest arguments)
               (multiple-value-bind (found job) (apply #'hashed work arguments)
                 (is = 2 (nth-value 1 (funcall found kind)) "~a" work)
                 (is = (evidence::hashing-total job) (car (evidence::hashing-done job)) "~a" work)
                 (is = 99 (tuatara:job-percent job) "~a" work)
                 job)))
        (all-done :made 'evidence::make-hash-files top hashes)
        (is string= (format nil "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855  empty~%")
            (file-text (place "ev-hashes/empty.sha256")))
        (all-done :same 'evidence::verify-hash-files (list (list top hashes "")))
        (all-done :same 'evidence::verify-list
                  (evidence::hashing-written (all-done :listed 'evidence::write-list top (place "work/"))) top)))))

(define-test (evidence hashes-stopped-part-way)
  ;; stopped at the third file: two hash files, whole, and the next run makes the others; of a list nothing is left,
  ;; and while one is written it has not its name
  (with-invented-places (place '() "ev/a" "ev/b" "ev/c" "ev/d" "work/")
    (let ((top (place "ev/")) (hashes (place "ev-hashes/")) (calls 0) (seen '()))
      (with-each-call (tuatara:file-sum function arguments)
          (progn (push (names-in (place "work/")) seen)
                 (when (= (incf calls) 3) (setf (car (getf (cddr arguments) :cancel)) t))
                 (apply function arguments))
        (is = 2 (nth-value 1 (funcall (hashed 'evidence::make-hash-files top hashes) :made)))
        (is = 2 (length (names-in hashes)))
        (is = 2 (nth-value 1 (funcall (hashed 'evidence::make-hash-files top hashes) :made)))
        (is = 0 (hash-files-checked top))
        (setf calls 0 seen '())
        (false (evidence::hashing-written (nth-value 1 (hashed 'evidence::write-list top (place "work/")))))
        (is = 3 calls)
        (is equal '() (names-in (place "work/")))
        (true (loop for (name) in seen always (uiop:string-suffix-p name ".part")))
        (setf calls 0)
        (is = 2 (nth-value 1 (funcall (hashed 'evidence::verify-hash-files (list (list top hashes ""))) :same)))))))

(define-test (evidence hashes-on-a-full-drive)
  ;; one that cannot be written is named and the rest made; none can: it ends after 20; a list leaves nothing
  (with-invented-places (place '() "ev/" "work/")
    (dotimes (i 25) (put-file (place (format nil "ev/~2,'0d" i)) "as found"))
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (let ((top (place "ev/")) (hashes (evidence::hashes-made (place "ev/"))) (calls 0) (failing '(3)))
      (flet ((fail-now ()
               (error 'tuatara:file-system-error :operation "write" :path "x" :errno sb-posix:enospc)))
        (with-each-call (tuatara:write-new-file function arguments)
            (if (or (eq failing :all) (member (incf calls) failing)) (fail-now) (apply function arguments))
          (setf failing :all)
          (let* ((job (evidence::make-hashing :title "Tested")) (tuatara.runtime::*job* job))
            (fail (evidence::make-hash-files job top hashes) 'tuatara:refusal)
            (is = 20 (evidence::counted job :failed)))
          (is equal '() (names-in hashes))
          ;; by its command: the result says it was not finished
          (let ((f (run-keys (list (format nil "C-x C-f C-a C-k ~a RET M-x ~a RET" (key-string (place "ev/00"))
                                           (key-string "evidence-make-hashes"))
                                   :wait)
                             :width 200 :height 30)))
            (true (tuatara.frontend.fake:fake-frame-showing f "NOT FINISHED. Could not make the hash files:"))
            (true (tuatara.frontend.fake:fake-frame-showing f "so for 20 files in a row")))
          (kill-buffers-visiting (place ""))
          (setf failing '(3))
          (let ((found (hashed 'evidence::make-hash-files top hashes)))
            (is = 1 (nth-value 1 (funcall found :failed)))
            (is = 24 (nth-value 1 (funcall found :made)))
            (is = 24 (length (names-in hashes)))))
        (with-each-call (tuatara.io:write-octets function arguments)
            (progn function arguments (fail-now))
          (fail (hashed 'evidence::write-list top (place "work/")) 'tuatara:file-system-error))
        (is equal '() (names-in (place "work/")))))))

(define-test (evidence hash-files-that-are-none)
  ;; a link, one that cannot be read, two lines, another digest, a sum too short, nothing in it: told, left as they are
  (with-invented-places (place '() "ev/a" "ev/b" "ev/c" "ev/d" "ev/e" "ev/f" "out" "ev-hashes/"
                                   ("ev-hashes/a.sha256" "out"))
    (let* ((top (place "ev/")) (hashes (place "ev-hashes/")) (all '("a" "b" "c" "d" "e" "f"))
           (texts (list nil (format nil "~a  b~%" *found-sum*) (format nil "~a  c~%~a  c~%" *found-sum* *found-sum*)
                        (format nil "~a  d~%" (make-string 32 :initial-element #\a))
                        (format nil "~a  e~%" (subseq *found-sum* 1)) "")))
      (put-file (place "out") (format nil "~a  a~%" *found-sum*))
      (loop for name in all for text in texts
            when text do (put-file (place (format nil "ev-hashes/~a.sha256" name)) text))
      (sb-posix:chmod (place "ev-hashes/b.sha256") 0)
      (is equal all (funcall (hashed 'evidence::make-hash-files top hashes) :cut))
      (is equal all (funcall (hashed 'evidence::verify-hash-files (list (list top hashes ""))) :cut))
      (loop for name in (cddr all) for text in (cddr texts)
            do (is string= text (file-text (place (format nil "ev-hashes/~a.sha256" name))))))))

(define-test (evidence files-to-verify-by-their-evidence)
  ;; what is in another named one is verified once; a link in evidence is told; two evidence directories at once
  (with-invented-places (place '() "one/a" "one/sub/b" "one/sub/c" "one/subway" "two/d" ("one/link" "one/a")
                                   "one-hashes/" "two-hashes/")
    (setf tuatara-user:*evidence-directories* (list (place "one/") (place "two/")))
    (flet ((targets (&rest names) (multiple-value-list (evidence::targets-of (mapcar #'place names)))))
      (is equal (list (list (list (place "one/") (place "one-hashes/") "a" "sub/" "subway")) '())
          (targets "one/sub/b" "one/subway" "one/sub" "one/a"))
      (is equal (list (list (list (place "one/") (place "one-hashes/") "")) '()) (targets "one/sub" "one" "one/a"))
      (is equal (list (list (list (place "two/") (place "two-hashes/") "d")) (list (place "one/link")))
          (targets "two/d" "one/link"))
      (is = 2 (length (first (targets "two/d" "one/a"))))
      (is equal '(nil "it is not there") (multiple-value-list (evidence::evidence-below (place "one/gone/x")))))))

(define-test (evidence file-that-cannot-be-looked-for-is-not-missing)
  ;; its directory cannot be entered now: it was not summed, and nobody can say it is gone
  (with-invented-places (place '() "ev/dir/a" "ev/dir/gone" "ev/b")
    (let ((top (place "ev/")) (hashes (place "ev-hashes/")))
      (hashed 'evidence::make-hash-files top hashes)
      (sb-posix:unlink (place "ev/dir/gone"))
      (is equal '("dir/gone") (funcall (hashed 'evidence::verify-hash-files (list (list top hashes ""))) :missing))
      (sb-posix:chmod (place "ev/dir") 0)
      (unwind-protect
           (dolist (found (list (hashed 'evidence::verify-hash-files (list (list top hashes "")))
                                (hashed 'evidence::make-hash-files top hashes)))
             (is equal '() (funcall found :missing))
             (is equal '("dir/" "dir/a" "dir/gone") (funcall found :failed)))
        (sb-posix:chmod (place "ev/dir") #o700)))))

(define-test (evidence each-sum-of-a-list-counts)
  ;; a file with a right MD5 and a wrong SHA-1, or two sums that differ, is not the same; one that cannot be read, or
  ;; is below a directory that cannot, was not verified and is not missing
  (with-invented-places (place '() "ev/a" "ev/b" "ev/c" "ev/shut" "ev/dir/d")
    (let ((md5 (tuatara:file-sum (place "ev/a") :md5)) (sha1 (tuatara:file-sum (place "ev/a") :sha1))
          (other (make-string 40 :initial-element #\0)))
      (put-file (place "list") (format nil "~a  a~%~a  a~%~a  b~%~a  b~%~a  c~%~a  c~%~a  shut~%~a  dir/d~%"
                                       md5 other other sha1 md5 sha1 md5 md5))
      (sb-posix:chmod (place "ev/shut") 0)
      (sb-posix:chmod (place "ev/dir") 0)
      (unwind-protect
           (multiple-value-bind (found job) (hashed 'evidence::verify-list (place "list") (place "ev/"))
             (is equal '("a") (funcall found :changed))
             (is equal '("b") (funcall found :clash))
             (is = 1 (nth-value 1 (funcall found :same)))
             (is equal '("dir/" "dir/d" "shut") (funcall found :failed))
             (is = 0 (nth-value 1 (funcall found :missing)))
             (true (search "MD5 and SHA-1: these sums show" (evidence::result-text job))))
        (sb-posix:chmod (place "ev/dir") #o700)))))

(define-test (evidence lists-at-their-limits)
  ;; the longest line and one octet more; a list larger than the memory for it
  (with-invented-places (place '() "ev/a")
    (flet ((list-of (octets)
             (put-file (place "list") (format nil "~a  ~a~%" *found-sum*
                                              (make-string (- octets 66) :initial-element #\x)))
             (hashed 'evidence::verify-list (place "list") (place "ev/"))))
      (is = 1 (nth-value 1 (funcall (list-of evidence::*longest-line*) :missing)))
      (fail (list-of (1+ evidence::*longest-line*)) 'tuatara:file-system-error)
      (with-each-call (tuatara:heap-budget function arguments) (progn function arguments 1000)
        (fail (list-of 1000) 'tuatara:refusal)
        (is = 1 (nth-value 1 (funcall (list-of 100) :missing)))))))

(define-test (evidence hash-directory-gone-or-shut)
  ;; the one remembered is not there, or cannot be written: another is asked for, none made in its stead
  (with-invented-places (place '() "ev/a" "kept/" "file")
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (let ((top (place "ev/")))
      (evidence::remember-hash-directory top (place "kept/"))
      (sb-posix:chmod (place "kept") #o500)
      (true (search "Nothing can be written in" (nth-value 1 (evidence::hashes-made top))))
      (true (search "nothing can be written in" (evidence::hashes-refusal (place "kept/") top)))
      (is string= (place "kept/") (evidence::hashes-kept top))
      (sb-posix:rmdir (place "kept"))
      (false (evidence::hashes-made top))
      (true (search "not there" (nth-value 1 (evidence::hashes-made top))))
      (false (evidence::hashes-kept top))
      (false (probe-file (place "ev-hashes/")))
      (true (search "is no directory" (evidence::hashes-refusal (place "file/") top)))
      (is equal '(nil nil) (multiple-value-list (evidence::hashes-refusal (place "new/") top))))))

(define-test (evidence marked-files-verified-from-a-list-of-files)
  (with-invented-places (place '() "ev/a" "ev/b" "ev/c" "ev/sub/d" "ev/sub/e" ("ev/link" "ev/a"))
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (hashed 'evidence::make-hash-files (place "ev/") (evidence::hashes-made (place "ev/")))
    (put-file (place "ev/b") "changed")
    (flet ((shown (keys words)
             (let ((f (run-keys (list (format nil "C-x d C-a C-k ~a RET" (key-string (place "ev/"))) :wait
                                      (format nil "~a M-x ~a RET" keys (key-string "evidence-verify-hashes")) :wait)
                                :width 240 :height 40)))
               (kill-buffers-visiting (place ""))
               (true (tuatara.frontend.fake:fake-frame-showing f words) "~a" words))))
      (shown "g f a RET m g f b RET m" "Verified against hash files: 1 CHANGED, 1 the same")
      (shown "U g f a RET m g f l i n k RET m" "Verified against hash files: 1 links, not followed, 1 the same")
      (shown "U g f s u b RET" "Verified against hash files: 2 the same"))))

(defun random-name-of (state)
  "A file name of up to 12 characters that lists must escape or may misread, by the
random STATE."
  (loop (let ((name (coerce (loop repeat (1+ (random 12 state))
                                  collect (char (format nil "ab \\*()=#-.'\"~c~c~cé" #\Newline #\Return #\Tab)
                                                (random 17 state)))
                            'string)))
          (unless (member name '("." "..") :test #'string=) (return name)))))

(define-test (evidence random-names-agree-with-coreutils)
  ;; lists written here are checked by sha256sum, and those of the coreutils programs, tagged or not, are read here;
  ;; the random state is a fixed one
  (with-invented-places (place '() "ev/" "work/")
    (let ((state (sb-ext:seed-random-state 20261227)) (top (place "ev/")) (names '()))
      (loop while (< (length names) 200) do (pushnew (random-name-of state) names :test #'string=))
      (call-then-remove
       (list top (place "ev-hashes/"))
       (lambda ()
         (dolist (name names) (tuatara:write-new-file (concatenate 'string top name) (tuatara:random-name)))
         (let ((list (evidence::hashing-written (nth-value 1 (hashed 'evidence::write-list top (place "work/"))))))
           (is = 0 (nth-value 1 (checked-by-sha256sum top list "--strict"))))
         (is = 200 (nth-value 1 (funcall (hashed 'evidence::make-hash-files top (place "ev-hashes/")) :made)))
         (is = 0 (hash-files-checked top))
         (dolist (program '("sha256sum" "sha1sum" "md5sum" "sha256sum --tag" "sha1sum --tag" "md5sum --tag"))
           (uiop:run-program (list "sh" "-c" (format nil "cd \"$0\" && find . -type f -exec ~a -- {} + > \"$1\""
                                                      program)
                                   top (place "coreutils")))
           (let ((found (hashed 'evidence::verify-list (place "coreutils") top)))
             (is = 200 (nth-value 1 (funcall found :same)) "~a" program)
             (is = 0 (+ (nth-value 1 (funcall found :unlisted)) (nth-value 1 (funcall found :missing)))
                 "~a" program))))))))

(defparameter *file-faults* '(:none :none :changed :gone :link :pipe :directory :shut)
  "What a file of the model may have become.")

(defparameter *hash-faults* '(:none :none :none :gone :empty :cut :other :link :shut :directory)
  "What a hash file of the model may have become.")

(defun outcome-expected (work file hash directory hash-directory new)
  "The outcome the model gives a file by the fault of it, of its hash file, of its
directory and of the directory of its hash file: a table written out by hand from
the design, none of the package's code. NEW is true of what was put there after
the hash files and the list were made. WORK is :VERIFY, :MAKE, :LIST or
:VERIFY-LIST; NIL when nothing is there to be told."
  (let ((there (member file '(:none :changed :shut))) (special (getf '(:link :link :pipe :other) file))
        (reachable (eq directory :ok)))
    (ecase work
      (:list (cond ((not reachable) nil) ((eq file :shut) :failed) (there :listed) (t special)))
      ;; the list is Tuatara's own: it names files only, so a link in the place of one, or of its directory, came later
      (:verify-list (cond ((and new (not reachable)) nil)
                          (new (if there :unlisted special))
                          ((eq directory :shut) :failed)
                          ((not reachable) :missing)
                          (t (getf '(:none :same :changed :changed :shut :failed) file :missing))))
      ((:verify :make)
       ;; what is known of its hash file: a directory in its place is none, and one that cannot be looked for is neither
       ;; there nor not there
       (let ((hash (cond ((member hash-directory '(:link :shut)) :untold)
                         ((or new (eq hash-directory :gone)) :none-there)
                         ((eq hash :gone) :none-there)
                         ((eq hash :none) :good)
                         ((member hash '(:empty :cut :shut)) :says-nothing)
                         ((member hash '(:other :link)) :of-its-name-only)
                         (t hash))))
         (if (and reachable there)
             (ecase hash
               (:untold :failed)
               (:none-there (cond ((eq work :verify) :bare) ((eq file :shut) :failed) (t :made)))
               ((:directory :says-nothing :of-its-name-only) :cut)
               (:good (if (eq work :make) :there (getf '(:none :same :changed :changed :shut :failed) file))))
             (ecase hash
               ;; no sum is known to be kept: a link or a pipe is only what it is, and what is not there is not known of
               ((:untold :none-there :directory) (and reachable special))
               (:says-nothing :cut)
               ((:good :of-its-name-only) (if (eq directory :shut) :failed :missing)))))))))

(define-test (evidence random-trees-agree-with-a-model)
  ;; trees with every kind of fault put in at random, the random state a fixed one: each file and hash file has the
  ;; outcome the model gives, no other is told, and the counts add up to what was met
  (let ((state (sb-ext:seed-random-state 20261227)) (seen (make-hash-table :test 'equal)))
    (dotimes (round 40)
      (with-invented-places (place '() "ev/" "work/" "out")
        (labels ((any (list) (nth (random (length list) state) list))
                 (at (&rest parts) (place (apply #'concatenate 'string parts)))
                 (take-away (path)
                   (if (eq :directory (tuatara:path-kind path :follow nil))
                       (uiop:run-program (list "rm" "-rf" "--" path))
                       (sb-posix:unlink path)))
                 (put (path fault text)
                   (unless (member fault '(:none :shut)) (take-away path))
                   (ecase fault
                     ((:none :gone))
                     (:shut (sb-posix:chmod path 0))
                     (:link (sb-posix:symlink (place "out") path))
                     (:pipe (sb-posix:mkfifo path #o600))
                     (:directory (sb-posix:mkdir path #o700))
                     ((:changed :empty :cut :other) (put-file path text)))))
          (let* ((top (place "ev/")) (hashes (place "ev-hashes/"))
                 (directories '("" "" "d0/" "d0/deep/" "d1/" "d2/" "d2/a/" "d2/a/b/"))
                 (files (loop for i below 24
                              collect (list (format nil "~af~d" (any directories) i) (any *file-faults*)
                                            (any *hash-faults*))))
                 (directory-faults (loop for d in '("d0/" "d1/" "d2/")
                                         collect (list d (any '(:ok :ok :shut :gone :link))
                                                       (any '(:ok :ok :ok :shut :gone :link)))))
                 ;; put beside the others once those have their hash files
                 (new (loop for i below 8
                            collect (list (format nil "~an~d" (evidence::directory-part (first (any files))) i)
                                          (any '(:none :link :link :pipe :shut)) nil)))
                 (faults (lambda (path)
                           (rest (or (find path directory-faults
                                           :test (lambda (path fault) (uiop:string-prefix-p (first fault) path)))
                                     '("" :ok :ok)))))
                 (used (lambda (d) (find d files :test (lambda (d file) (uiop:string-prefix-p d (first file))))))
                 (list nil))
            (loop for (path) in files
                  do (ensure-directories-exist (at "ev/" path))
                     (put-file (at "ev/" path) path))
            (hashed 'evidence::make-hash-files top hashes)
            (setf list (evidence::hashing-written (nth-value 1 (hashed 'evidence::write-list top (place "work/")))))
            (loop for (path file) in new
                  do (put-file (at "ev/" path) path)
                     (put (at "ev/" path) file ""))
            (loop for (path file hash) in files
                  do (put (at "ev/" path) file "changed")
                     (put (at "ev-hashes/" path ".sha256") hash
                          (ecase hash
                            (:cut (format nil "~a  ~a" *found-sum* path))
                            (:other (format nil "~a  elsewhere~%" *found-sum*))
                            ((:empty :none :gone :link :shut :directory) ""))))
            (put-file (at "ev-hashes/note.txt") "none of them")
            (loop for (d fault hash-fault) in directory-faults
                  when (funcall used d)
                    do (loop for (fault side) in (list (list fault "ev/") (list hash-fault "ev-hashes/"))
                             for path = (string-right-trim "/" (at side d))
                             unless (eq fault :ok) do (put path fault "")))
            (unwind-protect
                 (loop for (work . call) in `((:verify evidence::verify-hash-files ,(list (list top hashes "")))
                                              (:list evidence::write-list ,top ,(place "work/"))
                                              (:verify-list evidence::verify-list ,list ,top)
                                              (:make evidence::make-hash-files ,top ,hashes))
                       do (let ((expected '()) (job (nth-value 1 (apply #'hashed call))))
                            (flet ((expect (outcome)
                                     (when outcome
                                       (setf (gethash (list work outcome) seen) t)
                                       (incf (getf expected outcome 0)))))
                              (loop for entry in (append files new)
                                    for (path file hash) = entry
                                    do (destructuring-bind (directory hash-directory) (funcall faults path)
                                         (expect (outcome-expected work file hash directory hash-directory
                                                                   (and (member entry new) t)))))
                              ;; the directories that could not be gone through, and what is no hash file
                              (loop for (d fault hash-fault) in directory-faults
                                    when (funcall used d)
                                      do (expect (getf '(:shut :failed :link :link) fault))
                                         (when (member work '(:verify :make))
                                           (when (member hash-fault '(:shut :link)) (expect :shut))))
                              (when (member work '(:verify :make)) (expect :stray)))
                            (loop for (outcome) in evidence::*outcomes*
                                  do (is = (getf expected outcome 0) (evidence::counted job outcome)
                                         "~a ~a of round ~d: ~s ~s ~s" work outcome round files new directory-faults))
                            (is = (loop for (nil count) on expected by #'cddr sum count) (evidence::hashing-met job))
                            (is = (evidence::hashing-met job)
                                (loop for (outcome) in evidence::*outcomes* sum (evidence::counted job outcome)))))
              (uiop:run-program (list "chmod" "-R" "u+rwX" "--" top hashes) :ignore-error-status t))))))
    ;; the faults put in did reach every outcome a tree can have
    (dolist (outcome '((:verify :same) (:verify :changed) (:verify :missing) (:verify :cut) (:verify :failed)
                       (:verify :bare) (:verify :stray) (:verify :shut) (:verify :link)
                       (:verify :other) (:make :made) (:make :there) (:make :cut) (:make :missing) (:make :failed)
                       (:make :link) (:make :other) (:list :listed) (:list :failed)
                       (:verify-list :same) (:verify-list :changed) (:verify-list :missing) (:verify-list :failed)
                       (:verify-list :unlisted) (:verify-list :link) (:verify-list :other)))
      (true (gethash outcome seen) "~s" outcome))))

(defun verified (place &rest relatives)
  "What verifying RELATIVES, all when none are given, of the evidence directory ev/ of
PLACE against its hash files in ev-hashes/ finds, as HASHED gives it."
  (hashed 'evidence::verify-hash-files
          (list (list* (funcall place "ev/") (funcall place "ev-hashes/") (or relatives '(""))))))

(defun put-anew (path text)
  "Put a file holding TEXT in the place of the one at PATH, a read-only one too."
  (sb-posix:unlink path)
  (put-file path text))

(defun told (job)
  "The result of JOB as text."
  (evidence::result-text job))

(define-test (evidence hash-file-of-another-file)
  ;; b's hash file names a, which is there: b is missing, and a not passed for it; the other way round the same
  (with-invented-places (place '() "ev/a" "ev/b")
    (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
    (put-anew (place "ev-hashes/b.sha256") (format nil "~a  a~%" *found-sum*))
    (is equal '("b") (funcall (verified #'place) :cut))
    (sb-posix:unlink (place "ev/b"))
    (dolist (call (list (lambda () (verified #'place)) (lambda () (verified #'place "a" "b"))
                        (lambda () (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/")))))
      (multiple-value-bind (found job) (funcall call)
        (is equal '("b") (funcall found :missing))
        (is = 1 (+ (nth-value 1 (funcall found :same)) (nth-value 1 (funcall found :there))))
        (true (search "its hash file is that of a, and cannot be used" (told job)))))))

(define-test (evidence last-digit-of-a-sum-counts)
  (with-invented-places (place '() "ev/a" "ev/b" "ev-hashes/")
    (let ((nearly (concatenate 'string (subseq *found-sum* 0 63)
                               (if (char= (char *found-sum* 63) #\0) "1" "0"))))
      (put-file (place "ev-hashes/a.sha256") (format nil "~a  a~%" nearly))
      (put-file (place "ev-hashes/b.sha256") (format nil "~a  b~%" *found-sum*))
      (put-file (place "list") (format nil "~a  a~%~a  b~%" nearly *found-sum*))
      (dolist (found (list (verified #'place) (hashed 'evidence::verify-list (place "list") (place "ev/"))))
        (is equal '("a") (funcall found :changed))
        (is = 1 (nth-value 1 (funcall found :same)))))))

(define-test (evidence links-among-the-hash-files-not-followed)
  ;; a directory of hash files that is a link, right sums behind it, or that cannot be read: told once itself, each file
  ;; of it as one whose hash file cannot be looked for, whether all or some are verified
  (with-invented-places (place '() "ev/dir/a" "ev/dir/b" "ev/c")
    (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
    (rename-file (place "ev-hashes/dir") (place "moved"))
    (sb-posix:symlink (place "moved") (place "ev-hashes/dir"))
    (flet ((told-both (words &optional (by-files t))
             ;; a file alone is looked for by its name, and the directory it is in not listed
             (loop for (relatives shut) in `((("") t) (("dir/") t) (("dir/a" "dir/b") ,by-files))
                   do (multiple-value-bind (found job) (apply #'verified #'place relatives)
                        (is equal '("dir/a" "dir/b") (funcall found :failed))
                        (is equal (and shut (list (place "ev-hashes/dir/"))) (funcall found :shut))
                        (true (search words (told job)))))))
      (told-both "a link, which is not followed")
      (sb-posix:unlink (place "ev-hashes/dir"))
      (rename-file (place "moved") (place "ev-hashes/dir"))
      (sb-posix:chmod (place "ev-hashes/dir") 0)
      (unwind-protect (told-both "ermission denied" nil) (sb-posix:chmod (place "ev-hashes/dir") #o700)))
    ;; a hash file that is a link, its file gone
    (sb-posix:unlink (place "ev/c"))
    (sb-posix:rename (place "ev-hashes/c.sha256") (place "c"))
    (sb-posix:symlink (place "c") (place "ev-hashes/c.sha256"))
    (is equal '("c") (funcall (verified #'place) :missing))
    (is equal '("c") (funcall (verified #'place "c") :missing))
    ;; the file itself a link now, to what it was
    (put-file (place "was") "as found")
    (sb-posix:symlink (place "was") (place "ev/c"))
    (sb-posix:unlink (place "ev-hashes/c.sha256"))
    (sb-posix:rename (place "c") (place "ev-hashes/c.sha256"))
    (dolist (relative '("" "c"))
      (multiple-value-bind (found job) (verified #'place relative)
        (is equal '("c") (funcall found :missing))
        (true (search "a link is there now" (told job)))))
    ;; nor is a hash file read through a link put there meanwhile
    (sb-posix:symlink (place "ev-hashes/c.sha256") (place "led"))
    (false (evidence::read-hash-file (place "led") nil))))

(define-test (evidence hash-directory-by-a-link-not-taken)
  ;; a link where the hash files should be, beside the evidence, is not taken for them; the last one remembered holds
  (with-invented-places (place '() "ev/a" "out/" "one/" "two/" ("ev-hashes" "out"))
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (let ((top (place "ev/")))
      (false (evidence::hashes-kept top))
      (true (search "is there, and no directory" (nth-value 1 (evidence::hashes-made top))))
      (dolist (name '("one/" "two/"))
        (evidence::remember-hash-directory top (place name))
        (is string= (place name) (evidence::hashes-kept top)))
      (is = 1 (count top (evidence::hash-directories) :key #'car :test #'string=)))))

(define-test (evidence directory-swapped-meanwhile-told)
  ;; a directory put aside for a link to a copy of it, after it was met: neither its files nor its names are read
  (with-invented-places (place '() "ev/dir/a" "copy/a")
    (let ((top (place "ev/")))
      (hashed 'evidence::make-hash-files top (place "ev-hashes/"))
      (flet ((swap ()
               (unless (eq :symlink (tuatara:path-kind (place "ev/dir") :follow nil))
                 (sb-posix:rename (place "ev/dir") (place "aside"))
                 (sb-posix:symlink (place "copy") (place "ev/dir"))))
             (put-back ()
               (sb-posix:unlink (place "ev/dir"))
               (sb-posix:rename (place "aside") (place "ev/dir"))))
        (with-each-call (tuatara:file-sum function arguments) (progn (swap) (apply function arguments))
          (multiple-value-bind (found job) (verified #'place)
            (is equal '("dir/a") (funcall found :failed))
            (is = 0 (nth-value 1 (funcall found :same)))
            (true (search "another file now than the one looked at" (told job)))))
        (put-back)
        (let ((calls 0))
          (with-each-call (tuatara:directory-entries function arguments)
              (progn (when (and (string= (first arguments) (place "ev/dir/")) (= (incf calls) 2)) (swap))
                     (apply function arguments))
            (multiple-value-bind (found job) (verified #'place)
              (is equal '("dir/" "dir/a") (funcall found :failed))
              (is = 2 (evidence::hashing-met job))
              (true (search "another directory now" (told job))))))
        ;; swapped before a part of it is verified
        (is equal '("dir/a") (funcall (verified #'place "dir/a") :failed))
        (is equal '("dir/" "dir/a") (funcall (verified #'place "dir/") :failed))))))

(define-test (evidence hash-file-swapped-meanwhile-told)
  (with-invented-places (place '() "ev/a" "other")
    (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
    (with-each-call (tuatara:file-octets function arguments)
        (progn (ignore-errors (sb-posix:rename (place "other") (place "ev-hashes/a.sha256")))
               (apply function arguments))
      (multiple-value-bind (found job) (verified #'place)
        (is equal '("a") (funcall found :cut))
        (true (search "another file now" (told job))))))
  ;; the directory of them too, between it being met and listed
  (with-invented-places (place '() "ev/a" "other/")
    (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
    (let ((calls 0))
      (with-each-call (tuatara:directory-entries function arguments)
          (progn (when (and (string= (first arguments) (place "ev-hashes/")) (= (incf calls) 2))
                   (sb-posix:rename (place "ev-hashes") (place "aside"))
                   (sb-posix:rename (place "other") (place "ev-hashes")))
                 (apply function arguments))
        (multiple-value-bind (found job) (verified #'place)
          (is equal '("a") (funcall found :failed))
          (is equal (list (place "ev-hashes/")) (funcall found :shut))
          (true (search "another directory now" (told job))))))))

(define-test (evidence entry-that-cannot-be-examined-told)
  ;; a file, a directory and a hash file the system says nothing of
  (with-invented-places (place '() "ev/a" "ev/b" "ev/dir/c" "work/")
    (let ((top (place "ev/")) (hashes (place "ev-hashes/")) (unknown '("b" "dir")))
      (hashed 'evidence::make-hash-files top hashes)
      (with-each-call (tuatara:directory-entries function arguments)
          (multiple-value-bind (entries why stamp) (apply function arguments)
            (values (loop for entry in entries
                          collect (if (member (first entry) unknown :test #'string=) (subseq entry 0 4) entry))
                    why stamp))
        (is equal '("b" "dir/" "dir/c") (funcall (verified #'place) :failed))
        (is equal '("b" "dir/") (funcall (hashed 'evidence::write-list top (place "work/")) :failed))
        (setf unknown '("a.sha256"))
        (is equal '("a") (funcall (verified #'place) :cut))
        (is equal '("a") (funcall (hashed 'evidence::make-hash-files top hashes) :cut))
        (sb-posix:unlink (place "ev/a"))
        (is equal '("a") (funcall (verified #'place) :missing))))))

(define-test (evidence made-up-directory-told-not-entered)
  ;; as /proc below / is: told, with the hash files below it, and what comes after it still met
  (with-invented-places (place '() "ev/made/a" "ev/z")
    (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
    (let ((elsewhere (tuatara:path-stamp "/proc")))
      (with-each-call (tuatara:directory-entries function arguments)
          (multiple-value-bind (entries why stamp) (apply function arguments)
            (values (loop for entry in entries
                          collect (if (and (string= (first entry) "made") (string= (first arguments) (place "ev/")))
                                      (append (subseq entry 0 4) (list elsewhere))
                                      entry))
                    why stamp))
        (with-each-call (tuatara.io::file-system-class function arguments) (progn function arguments :pseudo)
          (dolist (last '(t nil))
            (multiple-value-bind (found job) (verified #'place)
              (is equal '("made/" "made/a") (funcall found :failed))
              (is = (if last 1 0) (nth-value 1 (funcall found :same)))
              (true (search "the system makes up what is in it" (told job))))
            ;; nothing after it
            (when last
              (sb-posix:unlink (place "ev/z"))
              (sb-posix:unlink (place "ev-hashes/z.sha256")))))))))

(define-test (evidence other-drives-told)
  ;; /dev has some mounted in it: only listed here
  (let* ((device (tuatara:stamp-dev (tuatara:path-stamp "/dev"))) (drives '())
         (mounted (loop for (name kind nil nil stamp) in (tuatara:directory-entries "/dev/" :stamps t :links nil)
                        when (and (eq kind :directory) stamp (/= device (tuatara:stamp-dev stamp)))
                          collect (concatenate 'string name "/"))))
    (evidence::map-met #'identity "/dev/" nil '("") (list nil) (lambda (path) (push path drives)))
    (is equal (sort mounted #'string<)
        (sort (remove-if (lambda (path) (> (count #\/ path) 1)) drives) #'string<))
    (true mounted "no drive is mounted in /dev here, so nothing was tested")
    (let ((job (evidence::make-hashing :title "Tested" :prefix "/ev/")))
      (funcall (evidence::drive-noted job) "stick/")
      (true (search "Other drives gone through, mounted on: /ev/stick/" (told job))))))

(define-test (evidence stopped-walk-is-no-end)
  ;; stopped before it began, or at the first thing met: an end by an error, never by returning as if all were met
  (with-invented-places (place '() "ev/a" "ev/b" "ev/dir/c")
    (dolist (relatives '(("") ("dir/") ("a" "b")))
      (let ((job (evidence::make-hashing :title "Tested")))
        (setf (car (tuatara:job-cancel job)) t)
        (let ((tuatara.runtime::*job* job))
          (fail (evidence::map-met #'identity (place "ev/") nil relatives (tuatara:job-cancel job))
                'tuatara.runtime::job-stopped)
          (fail (evidence::settle job "a" (lambda () :same)) 'tuatara.runtime::job-stopped)
          ;; asked to stop at the first thing met, with a directory still to go through
          (setf (car (tuatara:job-cancel job)) nil)
          (fail (evidence::map-met (lambda (met) (declare (ignore met)) (setf (car (tuatara:job-cancel job)) t))
                                   (place "ev/") nil '("") (tuatara:job-cancel job))
                'tuatara.runtime::job-stopped)
          ;; reading a list too, of comments alone
          (put-file (place "list") (format nil "# one~%# two~%"))
          (fail (evidence::read-sum-list (place "list") (place "ev/") #'list) 'tuatara.runtime::job-stopped)
          (is = 0 (evidence::hashing-met job)))))))

(define-test (evidence list-that-contradicts-itself)
  ;; a size that differs with the sum right, two sizes, two sums, a name twice in a list of Tuatara's own; a sum that
  ;; no line contradicts still tells a change
  (with-invented-places (place '() "ev/a" "ev/b" "ev/c" "ev/d" "work/")
    (flet ((verified-against (control &rest arguments)
             (put-file (place "list") (apply #'format nil control arguments))
             (hashed 'evidence::verify-list (place "list") (place "ev/"))))
      (let ((sum *found-sum*) (other (make-string 64 :initial-element #\0))
            (md5 (make-string 32 :initial-element #\0)))
        (multiple-value-bind (found job)
            (verified-against "# size: 9~%~a  a~%# size: 8~%~a  b~%# size: 9~%~a  b~%~a  c~%~a  c~%~a  d~%~a  d~%"
                              sum sum sum sum other sum sum)
          (is equal '("a" "b" "c") (funcall found :clash))
          (is = 1 (nth-value 1 (funcall found :same)))
          (dolist (words (list "its size does not: 9 octets in the list, 8 now" "two sizes of it: 8 and 9 octets"
                               (format nil "two SHA-256 sums of it: ~a and ~a" sum other)))
            (true (search words (told job)) "~a" words)))
        (is equal '("a") (funcall (verified-against "~a  a~%~a  a~%~a  a~%" sum other md5) :changed))
        ;; three sums, all shown: changed when it is none of them, else only contradicted
        (let ((sums (loop for digit in '(#\1 #\2 #\3) collect (make-string 64 :initial-element digit))))
          (multiple-value-bind (found job) (verified-against "~{~a  a~%~}" sums)
            (is equal '("a") (funcall found :changed))
            (is equal '() (funcall found :clash))
            (true (search (format nil "~{    kept: ~a~%~}    now:  ~a~%" sums sum) (told job)))
            (true (search (format nil "three SHA-256 sums of it: ~{~a, ~a and ~a~}" sums) (told job))))
          (multiple-value-bind (found job) (verified-against "~{~a  a~%~}~a  a~%" (butlast sums) sum)
            (is equal '("a") (funcall found :clash))
            (true (search (format nil "~{~a, ~a~} and ~a" (butlast sums) sum) (told job)))))
        ;; more sums than are kept: the right one may be past them, and nothing is said to be changed
        (multiple-value-bind (found job)
            (verified-against "~{~64,'0d  a~%~}" (loop for i from 1 to (1+ evidence::*contradictions-most*) collect i))
          (is equal '("a") (funcall found :clash))
          (true (search "and more, not shown here" (told job))))
        (is equal '("a") (funcall (verified-against "~a First~%~a  a~%~a  a~%# End: 2 files, 16 octets~%"
                                                    evidence::*list-heading* sum sum)
                                  :clash)))
      ;; each digest summed once, however many lines give one
      (let ((calls 0))
        (with-each-call (tuatara:file-sum function arguments) (progn (incf calls) (apply function arguments))
          (verified-against "~v@{~64,'0x  a~%~:*~}" 200 1)
          (is >= 1 calls))))))

(define-test (evidence unfinished-or-cut-short-said-first)
  ;; a list cut short, all its files the same: neither the message nor the result says only that
  (with-invented-places (place '() "ev/a" "ev/b" "work/")
    (let* ((top (place "ev/"))
           (text (file-text (evidence::hashing-written
                             (nth-value 1 (hashed 'evidence::write-list top (place "work/")))))))
      (put-file (place "cut") (subseq text 0 (search "# End" text)))
      ;; its last line there and cut within itself is no end either
      (put-file (place "within") (subseq text 0 (+ 20 (search "# End" text))))
      (is = 1 (nth-value 1 (funcall (hashed 'evidence::verify-list (place "within") top) :broken)))
      (multiple-value-bind (found job) (hashed 'evidence::verify-list (place "cut") top)
        (is = 1 (nth-value 1 (funcall found :broken)))
        (is string= "THE LIST IS NOT WHOLE, 2 the same" (evidence::result-words job))
        (true (search "Result: THE LIST IS NOT WHOLE, 2 the same" (told job)))))
    ;; stopped after the first: the work's result is made, says so, and is no whole one
    (let ((job (evidence::make-hashing :title "Tested" :verb "verify")))
      (let ((tuatara.runtime::*job* job))
        (fail (evidence::do-hashing job (lambda (job)
                                          (evidence::settle job "a" (lambda () :same))
                                          (setf (car (tuatara:job-cancel job)) t)
                                          (evidence::settle job "b" (lambda () :same))))
              'tuatara.runtime::job-stopped))
      (let ((text (tuatara:rope-string (evidence::hashing-text job))))
        (true (search "Result: NOT FINISHED, 1 the same" text))
        (true (search "NOT FINISHED. Stopped: the rest was not looked at" text))))))

(define-test (evidence result-within-the-memory-there-is)
  ;; one outcome with very many names leaves room for the others, and says how many it does not name
  (let ((job (evidence::make-hashing :title "Tested")))
    (with-each-call (tuatara:heap-budget function arguments) (progn function arguments 200000)
      (dotimes (i 5000) (evidence::settle job (format nil "name~d" i) (lambda () :unlisted)))
      (evidence::settle job "grave" (lambda () :changed)))
    (let ((text (told job)))
      ;; no more than its part, of what there is for all
      (true (< (length text) 4000))
      (true (search (format nil "CHANGED: the sum is not the one kept (1)~%  grave") text))
      (true (search "5,000 not in the list" text))
      (true (search "more, not named here" text)))))

(define-test (evidence result-made-on-the-job-s-thread)
  (with-invented-places (place '() "ev/a" "ev/b")
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (let ((threads '()))
      (with-each-call (evidence::result-text function arguments)
          (progn (push sb-thread:*current-thread* threads) (apply function arguments))
        (true (tuatara.frontend.fake:fake-frame-showing
               (run-keys (list (format nil "C-x C-f C-a C-k ~a RET M-x ~a RET" (key-string (place "ev/a"))
                                       (key-string "evidence-make-hashes"))
                               :wait)
                         :width 200 :height 30)
               "Hash files made: 2 hash files made")))
      (kill-buffers-visiting (place ""))
      (is = 1 (length threads))
      (false (member sb-thread:*current-thread* threads)))))

(define-test (evidence each-file-told-by-its-directory)
  ;; two evidence directories, a file of one name changed in one of them
  (with-invented-places (place '() "one/a" "two/a")
    (dolist (name '("one" "two"))
      (hashed 'evidence::make-hash-files (place (format nil "~a/" name)) (place (format nil "~a-hashes/" name))))
    (put-file (place "two/a") "changed")
    (is equal (list (place "two/a"))
        (funcall (hashed 'evidence::verify-hash-files
                         (loop for name in '("one" "two")
                               collect (list (place (format nil "~a/" name)) (place (format nil "~a-hashes/" name))
                                             "a")))
                 :changed))))

(define-test (evidence paths-in-words-keep-their-capitals)
  (is string= "Its hash files are in /Case/A" (evidence::sentence "its hash files are in /Case/A"))
  (with-invented-places (place '() "Case/ev/a" "Kept/")
    (setf tuatara-user:*evidence-directories* (list (place "Case/ev/")))
    (evidence::remember-hash-directory (place "Case/ev/") (place "Kept/"))
    (sb-posix:rmdir (place "Kept"))
    (true (search "Kept/" (nth-value 1 (evidence::hashes-made (place "Case/ev/")))))))

(define-test (evidence names-too-long-for-a-file)
  ;; the longest path there can be is looked for, one octet more is not kept; both are missing
  (with-invented-places (place '() "ev/a")
    (flet ((found (octets)
             (put-file (place "list") (format nil "~a  a~%~a  ~a~%" *found-sum* *found-sum*
                                              (make-string octets :initial-element #\x)))
             (hashed 'evidence::verify-list (place "list") (place "ev/"))))
      (dolist (octets (list evidence::*longest-name* (1+ evidence::*longest-name*)))
        (multiple-value-bind (found job) (found octets)
          (is = 1 (nth-value 1 (funcall found :missing)) "~d" octets)
          (is = 1 (nth-value 1 (funcall found :same)) "~d" octets)
          (is eq (> octets evidence::*longest-name*)
              (and (search "no file can have so long a path" (told job)) t)))))))

(define-test (evidence hash-file-of-a-long-name-gone)
  ;; its line tells the name; when that is of another file it is a hash file that cannot be used, no file missing
  (with-invented-places (place '() "ev/")
    (let* ((name (make-string 252 :initial-element #\x)) (hash (evidence::hash-file-path (place "ev-hashes/") name)))
      (tuatara:write-new-file (place (concatenate 'string "ev/" name)) "as found")
      (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
      (is equal (list t) (list (nth-value 1 (evidence::hash-file-stem (tuatara:native-file-name hash)))))
      (sb-posix:unlink (place (concatenate 'string "ev/" name)))
      (is equal (list name) (funcall (verified #'place) :missing))
      (is equal (list name) (funcall (verified #'place name) :missing))
      (put-anew hash (format nil "~a  other~%" *found-sum*))
      (let ((found (verified #'place)))
        (is equal (list hash) (funcall found :cut))
        (is = 0 (nth-value 1 (funcall found :missing)))))))

(define-test (evidence list-not-written-among-hash-files)
  (with-invented-places (place '() "ev/a" "work/" "kept/" "x-hashes/")
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
    (evidence::remember-hash-directory (place "other/") (place "kept/"))
    (dolist (name '("ev-hashes/" "ev-hashes/deep/" "kept/"))
      (fail (evidence::check-not-hash-files (place name)) 'tuatara:refusal))
    (false (evidence::check-not-hash-files (place "work/")))
    ;; only a name like it: what it is beside is no evidence
    (false (evidence::check-not-hash-files (place "x-hashes/")))
    ;; by its command, and one put there by hand is told, no file of it said to be missing
    (true (tuatara.frontend.fake:fake-frame-showing
           (run-keys (list (format nil "C-x C-f C-a C-k ~a RET C-u M-x ~a RET" (key-string (place "ev/a"))
                                   (key-string "evidence-make-hashes"))
                           :wait (format nil "RET C-a C-k ~a RET" (key-string (place "ev-hashes/"))) :wait)
                     :width 240 :height 30)
           "holds the hash files of evidence"))
    (kill-buffers-visiting (place ""))
    (put-file (place "ev-hashes/notes.txt") "x")
    (put-file (place "ev-hashes/all.sha256") (format nil "~a  a~%~a  b~%" *found-sum* *found-sum*))
    (let ((found (verified #'place)))
      (is equal (list (place "ev-hashes/notes.txt")) (funcall found :stray))
      (is equal (list (place "ev-hashes/all.sha256")) (funcall found :cut))
      (is = 0 (nth-value 1 (funcall found :missing))))))

(define-test (evidence links-in-evidence-not-followed-by-the-commands)
  ;; the directory to list or verify, and the list, reached by a link in evidence: refused, the link not read for it
  (with-invented-places (place '() "ev/dir/a" "ev/list" ("ev/way" "ev/dir") ("ev/l" "ev/list") "work/")
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (put-file (place "work/list") (format nil "~a  a~%" *found-sum*))
    (dolist (link '("ev/way" "ev/l")) (put-link-access-time-back (place link)))
    (fail (evidence::directory-to-read (place "ev/way/")) 'tuatara:refusal)
    (fail (evidence::refuse-link (place "ev/l")) 'tuatara:refusal)
    (dolist (link '("ev/way" "ev/l")) (is = 946684800 (link-access-time (place link)) "~a" link))
    (flet ((refused (command &rest names)
             (true (tuatara.frontend.fake:fake-frame-showing
                    (run-keys (list (format nil "C-x C-f C-a C-k ~a RET C-u M-x ~a RET" (key-string (place "work/list"))
                                            (key-string command))
                                    :wait
                                    (format nil "~{C-a C-k ~a RET~^ ~}"
                                            (mapcar (lambda (name) (key-string (place name))) names))
                                    :wait)
                              :width 240 :height 30)
                    "is a link in evidence, and to follow it changes its time of access: it is not followed")
                   "~a ~a" command names)
             (kill-buffers-visiting (place ""))))
      (refused "evidence-make-hashes" "ev/way/" "work/")
      (refused "evidence-verify-hashes" "work/list" "ev/way/")
      (refused "evidence-verify-hashes" "ev/l" "ev/dir/"))
    ;; nor by the questions, which offer the names beside them
    (dolist (link '("ev/way" "ev/l")) (is = 946684800 (link-access-time (place link)) "~a" link))
    (is equal '("list") (names-in (place "work/")))))

(define-test (evidence verifying-and-listing-leave-the-evidence-as-it-was)
  ;; every time and permission, of files, links and directories, stays through each kind of work
  (with-invented-places (place '() "ev/a" "ev/dir/b" ("ev/link" "ev/a") "work/")
    (let* ((top (place "ev/")) (all (mapcar #'place '("ev/link" "ev/dir/b" "ev/a" "ev/dir/" "ev/"))) (list nil))
      (hashed 'evidence::make-hash-files top (place "ev-hashes/"))
      (uiop:run-program (list* "touch" "-h" "-a" "-d" "2001-01-01" all))
      (let ((before (all-times all)))
        (verified #'place)
        (is string= before (all-times all))
        (verified #'place "a" "dir/")
        (is string= before (all-times all))
        (setf list (evidence::hashing-written (nth-value 1 (hashed 'evidence::write-list top (place "work/")))))
        (is string= before (all-times all))
        (hashed 'evidence::verify-list list top)
        (is string= before (all-times all))))))

(define-test (evidence change-while-summed-told-by-each-work)
  ;; by the list and by both ways to verify: not summed, never the same
  (with-invented-places (place '() "ev/a" "ev/b" "work/")
    (let* ((top (place "ev/"))
           (list (progn (hashed 'evidence::make-hash-files top (place "ev-hashes/"))
                        (evidence::hashing-written (nth-value 1 (hashed 'evidence::write-list top (place "work/")))))))
      (with-each-call (tuatara.defaults::sum-source function arguments)
          (multiple-value-prog1 (apply function arguments) (sb-posix:chmod (place "ev/a") #o600) (sleep 1/50)
            (put-file (place "ev/a") "as found"))
        (dolist (found (list (verified #'place) (hashed 'evidence::verify-list list top)))
          (is equal '("a") (funcall found :failed))
          (is = 1 (nth-value 1 (funcall found :same))))
        (multiple-value-bind (found job) (hashed 'evidence::write-list top (place "work/"))
          (is equal '("a") (funcall found :failed))
          (let ((text (file-text (evidence::hashing-written job))))
            (true (search "# not summed: a: " text))
            (true (search "# End: 1 files, 8 octets" text))))))))

(define-test (evidence nothing-written-in-evidence)
  ;; neither a list nor the result kept, in the evidence listed or in other evidence
  (with-invented-places (place '() "ev/a" "other/b" "work/")
    (setf tuatara-user:*evidence-directories* (list (place "ev/") (place "other/")))
    (flet ((shown (words &rest keys)
             ;; wide enough for the message to be whole, however long the names of the places are
             (true (tuatara.frontend.fake:fake-frame-showing
                    (run-keys keys :width (+ 240 (* 4 (length (place "")))) :height 30) words)
                   "~a" words)
             (kill-buffers-visiting (place ""))))
      (let ((visit (format nil "C-x C-f C-a C-k ~a RET" (key-string (place "ev/a"))))
            (make (format nil "M-x ~a RET" (key-string "evidence-make-hashes"))))
        (shown "is an evidence directory" visit (format nil "C-u ~a" make) :wait
               (format nil "RET C-a C-k ~a RET" (key-string (place "other/"))) :wait)
        (shown "is an evidence directory" visit make :wait
               (format nil "C-x o C-x C-w C-a C-k ~a RET" (key-string (place "other/result"))) :wait)))
    (is equal '("b") (names-in (place "other/")))
    (is equal '("a") (names-in (place "ev/")))))

(define-test (evidence hashes-stopped-by-the-command)
  ;; M-x stop-job while a file is summed: said, the result not finished
  (with-invented-places (place '() "ev/a" "ev/b" "ev/c")
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (let ((calls 0))
      (with-each-call (tuatara:file-sum function arguments)
          (progn (when (= (incf calls) 2)
                   (loop repeat 1000 until (car (getf (cddr arguments) :cancel)) do (sleep 1/100)))
                 (apply function arguments))
        (let ((f (run-keys (list (format nil "C-x C-f C-a C-k ~a RET M-x ~a RET" (key-string (place "ev/a"))
                                         (key-string "evidence-make-hashes"))
                                 (session-awaited (lambda (f) (declare (ignore f)) (= calls 2))
                                                  :then (list "M-x s t o p - j o b RET y RET" :wait)))
                           :width 200 :height 30)))
          (kill-buffers-visiting (place ""))
          (true (tuatara.frontend.fake:fake-frame-showing f "NOT FINISHED. Stopped: the rest was not looked at"))
          ;; the message too: that it was stopped, then what was done
          (true (tuatara.frontend.fake:fake-frame-showing f "topped" ". Hash files made: 1 hash files made"))
          (is equal '("a.sha256") (names-in (place "ev-hashes/"))))))))

(define-test (evidence many-marked-files-one-look-each)
  ;; the directory of hash files is not listed for each file marked, nor is evidence looked at again for each
  (with-invented-places (place '() "ev/")
    (dotimes (i 300) (put-file (place (format nil "ev/~d" i)) "as found"))
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
    (let ((listed 0))
      (with-each-call (tuatara:directory-entries function arguments) (progn (incf listed) (apply function arguments))
        (let* ((job (evidence::make-hashing)) (tuatara.runtime::*job* job)
               (targets (evidence::targets-of (loop for i below 300 collect (place (format nil "ev/~d" i))))))
          (is = 302 (length (first targets)))
          (is = 300 (nth-value 1 (funcall (hashed 'evidence::verify-hash-files targets) :same)))
          (is = 0 listed))))))

(define-test (evidence outermost-of-paths)
  (is equal '("") (evidence::outermost '("a" "" "b/")))
  (is equal '("a" "b/" "b.c" "c/d") (sort (evidence::outermost '("c/d" "b/x" "b/" "a" "b.c" "b/y/z" "a")) #'string<
                                          :key (lambda (path) (substitute #\- #\/ path))))
  (is equal '() (evidence::outermost '())))

(define-test (evidence list-names-below-what-was-not-read)
  ;; names in order around a directory not read: only those in it are not judged
  (let ((job (evidence::make-hashing)) (files (make-hash-table :test 'equal)))
    (dolist (name '("a" "d" "d/x" "d/y/z" "d0" "d.x" "l/1" "m")) (setf (gethash name files) t))
    (evidence::settle-not-met job files (list "l/" "d/"))
    (is = 3 (evidence::counted job :failed))
    (is = 5 (evidence::counted job :missing))
    (evidence::settle-not-met job files (list "/"))
    (is = 11 (evidence::counted job :failed))))

(define-test (evidence entries-that-cannot-be-looked-for)
  (with-each-call (tuatara:evidence-entries function arguments) (progn function arguments (tuatara:refuse "no memory"))
    (true (search "nothing is written until they can: " (evidence::entries-text)))))

(define-test (evidence never-missing-without-a-hash-file-known)
  ;; a link, a pipe and a file whose hash files cannot be looked for: each told as what it is, and that this cannot be
  ;; told; one that is gone too. The directory of them that is shut is named with what is not known by it
  (with-invented-places (place '() "ev/p/a" "ev/p/gone" ("ev/p/l" "ev/p/a"))
    (sb-posix:mkfifo (place "ev/p/pipe") #o600)
    (let ((make (lambda () (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/")))))
      (funcall make)
      (sb-posix:unlink (place "ev/p/gone"))
      (sb-posix:chmod (place "ev-hashes/p") 0)
      (unwind-protect
           (loop for (whole . call) in (list (cons t make)
                                             (cons t (lambda () (verified #'place)))
                                             (cons t (lambda () (verified #'place "p/")))
                                             (cons nil (lambda () (verified #'place "p/a" "p/gone" "p/l" "p/pipe"))))
                 do (multiple-value-bind (found job) (funcall call)
                      (is equal '() (funcall found :missing))
                      (is equal '("p/l") (funcall found :link))
                      (is equal '("p/pipe") (funcall found :other))
                      (is equal (if whole '("p/a") '("p/a" "p/gone")) (funcall found :failed))
                      (is equal (and whole (list (place "ev-hashes/p/"))) (funcall found :shut))
                      (dolist (name '("p/a" "p/l" "p/pipe"))
                        (true (search (format nil "  ~a~%    its hash file cannot be looked for: " name) (told job))))
                      (when whole
                        (true (search (format nil "DIRECTORIES OF HASH FILES THAT CANNOT BE READ (1)~%Which files had")
                                      (told job)))
                        (is < (search "NOT SUMMED, so" (told job))
                            (search "DIRECTORIES OF HASH FILES THAT" (told job))))))
        (sb-posix:chmod (place "ev-hashes/p") #o700))))
  ;; its evidence gone as well: that nothing can be told of its files is said, and among the grave ones
  (with-invented-places (place '() "ev/p/a" "ev/b" "out/")
    (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
    (uiop:run-program (list "rm" "-rf" "--" (place "ev/p") (place "ev-hashes/p")))
    (sb-posix:symlink (place "out") (place "ev-hashes/p"))
    (multiple-value-bind (found job) (verified #'place)
      (is equal (list (place "ev-hashes/p/")) (funcall found :shut))
      (is equal '() (funcall found :stray))
      (is string= "1 DIRECTORIES OF HASH FILES NOT READ, 1 the same" (evidence::result-words job))))
  ;; the file a has the place of the hash files of a.sha256/
  (with-invented-places (place '() "ev/a" "ev/a.sha256/x" ("ev/a.sha256/l" "ev/a"))
    (dotimes (i 2)
      (dolist (found (list (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/")) (verified #'place)))
        (is equal '() (funcall found :missing))
        (is equal '("a.sha256/l") (funcall found :link))
        (is equal '("a.sha256/x") (funcall found :failed))))
    ;; one alone, gone now
    (sb-posix:unlink (place "ev/a.sha256/x"))
    (is equal '() (funcall (verified #'place "a.sha256/x") :missing))))

(define-test (evidence missing-named-whatever-has-its-name-now)
  ;; the file gone, and a directory, a link or a pipe called as it was or as its hash file is
  (dolist (taken '("a" "a.sha256"))
    (loop for (how . put) in (list (cons "a directory" (lambda (path) (sb-posix:mkdir path #o700)))
                                   (cons "a link" (lambda (path) (sb-posix:symlink "/nowhere" path)))
                                   (cons "neither a file nor a directory" (lambda (path) (sb-posix:mkfifo path #o600))))
          do (with-invented-places (place '() "ev/a" "ev/z")
               (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
               (sb-posix:unlink (place "ev/a"))
               (funcall put (place (format nil "ev/~a" taken)))
               (dolist (call (list (lambda () (verified #'place))
                                   (lambda () (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/")))
                                   (lambda ()
                                     (verified #'place (if (equal (list taken how) '("a" "a directory")) "a/" "a")))))
                 (multiple-value-bind (found job) (funcall call)
                   (is equal '("a") (funcall found :missing) "~a ~a" taken how)
                   (when (string= taken "a")
                     (true (search (format nil "  a~%    ~a" (if (string= how "neither a file nor a directory")
                                                                 "what is there now is neither"
                                                                 (format nil "~a is there now" how)))
                                   (told job))
                           "~a" how)))))))
  ;; a file in the place of a directory: each file that was below it, and why
  (with-invented-places (place '() "ev/d/x" "ev/d/deep/y")
    (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
    (uiop:run-program (list "rm" "-rf" "--" (place "ev/d")))
    (put-file (place "ev/d") "a file now")
    (multiple-value-bind (found job) (verified #'place)
      (is equal '("d/deep/y" "d/x") (funcall found :missing))
      (is equal '("d") (funcall found :bare))
      (true (search (format nil "  d/x~%    at d there is a file, and no directory now") (told job))))))

(define-test (evidence directory-in-the-place-of-a-hash-file)
  ;; a.sha256/ was there first and has its hash files; a came later. What is gone from the one is named, and the other
  ;; told to have no hash file that can be used
  (with-invented-places (place '() "ev/a.sha256/x" "ev/a.sha256/y")
    (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
    (put-file (place "ev/a") "as found")
    (sb-posix:unlink (place "ev/a.sha256/x"))
    (dolist (found (list (verified #'place) (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))))
      (is equal '("a.sha256/x") (funcall found :missing))
      (is equal '("a") (funcall found :cut)))
    (uiop:run-program (list "rm" "-rf" "--" (place "ev/a.sha256")))
    (is equal '("a.sha256/x" "a.sha256/y") (funcall (verified #'place) :missing))))

(define-test (evidence failures-of-one-directory-end-nothing)
  ;; more than 20 files whose hash files have no place, in one directory: told, and the rest made, by the command too
  (with-invented-places (place '() "ev/d/a" "ev/e/z")
    (dotimes (i 30)
      (let ((path (place (format nil "ev/d/a.sha256/~2,'0d" i)))) (ensure-directories-exist path) (put-file path "x")))
    (setf tuatara-user:*evidence-directories* (list (place "ev/")))
    (let ((f (run-keys (list (format nil "C-x C-f C-a C-k ~a RET M-x ~a RET" (key-string (place "ev/e/z"))
                                     (key-string "evidence-make-hashes"))
                             :wait)
                       :width 200 :height 60)))
      (kill-buffers-visiting (place ""))
      (true (tuatara.frontend.fake:fake-frame-showing
             f "Result: 1 DIRECTORIES OF HASH FILES NOT READ, 30 NOT SUMMED, 2 hash files made")))
    (is equal '("a.sha256") (names-in (place "ev-hashes/d/")))
    (is equal '("z.sha256") (names-in (place "ev-hashes/e/"))))
  ;; a directory nothing can be written in: its files are not summed one after another only to be told so
  (with-invented-places (place '() "ev/c/a" "ev/d/a" "ev/e/a")
    (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
    (sb-posix:mkdir (place "ev/d/sub") #o700)
    (dotimes (i 25) (dolist (d '("c" "d" "d/sub" "e")) (put-file (place (format nil "ev/~a/new~d" d i)) "x")))
    (sb-posix:chmod (place "ev-hashes/d") #o500)
    (unwind-protect
         (let ((summed 0))
           (with-each-call (tuatara:file-sum function arguments) (progn (incf summed) (apply function arguments))
             (multiple-value-bind (found job)
                 (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
               (is = 50 (nth-value 1 (funcall found :failed)))
               (is = 50 (nth-value 1 (funcall found :made)))
               (is = 52 summed)
               (true (search "nothing can be written in" (told job))))))
      (sb-posix:chmod (place "ev-hashes/d") #o700)))
  ;; 20 failures of a full drive, never 20 in a row; and many of names just taken, which are each file's own
  (with-invented-places (place '() "ev/")
    (dotimes (i 45) (put-file (place (format nil "ev/~2,'0d" i)) "x"))
    (let ((calls 0) (errno sb-posix:enospc))
      (with-each-call (tuatara:write-new-file function arguments)
          (if (and errno (zerop (mod (incf calls) (if (eql errno sb-posix:enospc) 20 1000))))
              (apply function arguments)
              (error 'tuatara:file-system-error :operation "write" :path "x" :reason "y" :errno errno))
        (dolist (made '(2 0))
          (let ((found (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))))
            (is = made (nth-value 1 (funcall found :made)))
            (is = 43 (nth-value 1 (funcall found :failed))))
          (setf errno sb-posix:eexist))))))

(define-test (evidence directory-of-hash-files-taken-away-meanwhile)
  ;; the one hash file being written is told, and the next has its directory again
  (with-invented-places (place '() "ev/d/a" "ev/d/b" "ev/d/c")
    (let ((calls 0))
      (with-each-call (tuatara:write-new-file function arguments)
          (progn (when (= (incf calls) 2) (uiop:run-program (list "rm" "-rf" "--" (place "ev-hashes/d"))))
                 (apply function arguments))
        (let ((found (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))))
          (is equal '("d/b") (funcall found :failed))
          (is = 2 (nth-value 1 (funcall found :made)))))
      (is equal '("c.sha256") (names-in (place "ev-hashes/d/"))))))

(define-test (evidence hash-file-written-elsewhere-not-made)
  ;; the directory of a hash file swapped for a link before it is written, or moved while it is:
  ;; not counted as made, and none left where the link leads
  (dolist (when '(:before :open))
    (with-invented-places (place '() "ev/d/a" "ev/d/b" "ev-hashes/d/" "out/")
      (flet ((swap ()
               (unless (eq :symlink (tuatara:path-kind (place "ev-hashes/d") :follow nil))
                 (sb-posix:rename (place "ev-hashes/d") (place "aside"))
                 (sb-posix:symlink (place "out") (place "ev-hashes/d")))))
        (with-each-call (tuatara:file-sum function arguments)
            (progn (when (eq when :before) (swap)) (apply function arguments))
          (with-each-call (tuatara.io:write-octets function arguments)
              (progn (when (eq when :open) (swap)) (apply function arguments))
            (multiple-value-bind (found job) (hashed 'evidence::make-hash-files (place "ev/") (place "ev-hashes/"))
              (is equal '("d/a" "d/b") (funcall found :failed) "~a" when)
              (is = 0 (nth-value 1 (funcall found :made)) "~a" when)
              (true (search (if (eq when :open) "moved meanwhile" "reached by a link now") (told job)) "~a" when))))
        (is equal '() (names-in (place "out/")))
        (is equal '() (names-in (place "aside/"))))))
  ;; the directory of them all may be a link, when that is the one asked for
  (with-invented-places (place '() "ev/d/a" "real/" ("asked" "real"))
    (is = 1 (nth-value 1 (funcall (hashed 'evidence::make-hash-files (place "ev/") (place "asked/")) :made)))
    (is equal '("a.sha256") (names-in (place "real/d/")))))

(define-test (evidence marked-directory-gone-told)
  ;; gone since it was marked, with no hash files of it either: named, not passed over
  (with-invented-places (place '() "ev/a" "ev-hashes/")
    (multiple-value-bind (found job) (verified #'place "gone/")
      (is equal '("gone/") (funcall found :failed))
      (true (search (format nil "  gone/~%    it is not there") (told job))))))

(define-test (evidence other-drives-told-by-each-work)
  ;; a directory met with the numbers of another drive
  (with-invented-places (place '() "ev/a" "ev/stick/b" "work/")
    (let* ((top (place "ev/")) (elsewhere (tuatara:path-stamp "/dev/shm/"))
           (list (evidence::hashing-written (nth-value 1 (hashed 'evidence::write-list top (place "work/"))))))
      (isnt = (tuatara:stamp-dev elsewhere) (tuatara:stamp-dev (tuatara:path-stamp top)))
      (with-each-call (tuatara:directory-entries function arguments)
          (multiple-value-bind (entries why stamp) (apply function arguments)
            (values (loop for entry in entries
                          collect (if (string= (first entry) "stick")
                                      (append (subseq entry 0 4) (list elsewhere))
                                      entry))
                    why stamp))
        (loop for (work . arguments) in `((evidence::make-hash-files ,top ,(place "ev-hashes/"))
                                          (evidence::verify-hash-files ,(list (list top (place "ev-hashes/") "")))
                                          (evidence::write-list ,top ,(place "work/"))
                                          (evidence::verify-list ,list ,top))
              do (true (search (format nil "mounted on: stick/~%") (told (nth-value 1 (apply #'hashed work arguments))))
                       "~a" work))))))

(define-test (evidence own-list-known-by-either-end)
  ;; a list of Tuatara's without its first line, its last, or lines between: never passed as whole
  (with-invented-places (place '() "ev/a" "ev/b" "work/")
    (let* ((top (place "ev/"))
           (text (file-text (evidence::hashing-written
                             (nth-value 1 (hashed 'evidence::write-list top (place "work/"))))))
           (body (subseq text (1+ (position #\Newline text)))) (line (format nil "~a  b~%" *found-sum*)))
      (flet ((against (text)
               (put-file (place "list") text)
               (multiple-value-bind (found job) (hashed 'evidence::verify-list (place "list") top)
                 (values (nth-value 1 (funcall found :broken)) (told job) found)))
             (without (part text)
               (let ((start (search part text)))
                 (concatenate 'string (subseq text 0 start) (subseq text (+ start (length part)))))))
        (is = 0 (against text))
        (is = 0 (against (format nil "~a~%  ~%" text)))
        (loop for (text . words) in (list (list body "its first line is not there")
                                          (list (without line body) "its first line is not there"
                                                "it ends by saying 2 files, and has 1")
                                          (list (without line text) "it ends by saying 2 files, and has 1")
                                          (list (concatenate 'string text "# one more")
                                                "there is more after its last line")
                                          (list (concatenate 'string text line) "has 3"))
              do (multiple-value-bind (count result) (against text)
                   (is = 1 count)
                   (dolist (words words) (true (search words result) "~a" words))))
        ;; a file named twice in it is told as in one that is whole
        (is equal '("b") (funcall (nth-value 2 (against (concatenate 'string body line))) :clash))
        ;; what another program wrote is whole as it is, with a comment that only looks like the last line too
        (is = 0 (against (format nil "~a  a~%# End: 5~%~a" *found-sum* line)))
        ;; the list itself, below the directory it is about
        (put-file (place "ev/list") text)
        (multiple-value-bind (found job) (hashed 'evidence::verify-list (place "ev/list") top)
          (is equal '("list") (funcall found :unlisted))
          (true (search (format nil "  list~%    it is the list itself") (told job))))))))

(define-test (evidence link-in-the-place-of-a-listed-file)
  ;; missing by a list of Tuatara's, which sums no link; by another's nothing is known, as md5sum follows them
  (with-invented-places (place '() "ev/d/a" "ev/b" "ev/c" "out/a" "work/")
    (let* ((top (place "ev/"))
           (own (evidence::hashing-written (nth-value 1 (hashed 'evidence::write-list top (place "work/"))))))
      (put-file (place "other") (format nil "~a  b~%~:*~a  c~%~:*~a  d/a~%" *found-sum*))
      (uiop:run-program (list "rm" "-rf" "--" (place "ev/d") (place "ev/b") (place "ev/c")))
      (sb-posix:symlink (place "out") (place "ev/d"))
      (sb-posix:symlink (place "out/a") (place "ev/b"))
      (sb-posix:mkfifo (place "ev/c") #o600)
      (let ((found (hashed 'evidence::verify-list own top)))
        (is equal '("b" "c" "d/a") (funcall found :missing))
        (is equal '("d") (funcall found :link)))
      (let ((found (hashed 'evidence::verify-list (place "other") top)))
        (is equal '("c") (funcall found :missing))
        (is equal '("b" "d/a") (funcall found :failed))))))
