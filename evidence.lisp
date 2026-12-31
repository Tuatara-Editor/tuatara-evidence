;;;; evidence.lisp --- Files of evidence shown as such, asked about, copied out, and their hashes kept.
;;;; Copyright (C) 2026 Michael A Jones.  GPL-3.0-or-later; see LICENSE.
;;;; Needs: Tuatara 0.90.82
;;;;
;;;; A package, not part of the editor: loaded by a load-package line in the
;;;; init file, as README.md shows.
;;;;
;;;; Tuatara itself writes nothing in the directories *evidence-directories*
;;;; names and opens their files safely, this package loaded or not. This adds
;;;; what helps in working with them.
;;;;
;;;; The mode line says Evidence, before the buffer's name, for a file in one.
;;;; M-x evidence-describe says whether a file is evidence and by which entry;
;;;; M-x evidence-copy-out copies files out, each checked, with a log.
;;;; M-x evidence-make-hashes keeps the SHA-256 of each file beside the evidence,
;;;; and M-x evidence-verify-hashes checks files against that, or against a list.

(defpackage #:evidence
  (:use #:cl #:tuatara)
  (:documentation "Files of evidence shown as such, asked about, copied out, and their hashes kept."))

(in-package #:evidence)

;;; In the mode line

(defun evidence-sign (editor buffer)
  "Mode line function, just before the buffer's name: Evidence, in the face
:mode-line-evidence, for a file in an evidence directory."
  (declare (ignore editor))
  (and (buffer-evidence buffer) (list " Evidence " :mode-line-evidence)))

;;; Asking

(defparameter *looked-through-most* 20000
  "The most directories looked through for those one entry of *EVIDENCE-DIRECTORIES*
marks.")

(defun entry-directories (entry)
  "The directories on disk that ENTRY, one of EVIDENCE-ENTRIES, marks, native names
ending in /, and as a second value whether all were looked for. For a pattern,
at most *LOOKED-THROUGH-MOST* directories are looked through, no link followed,
no drive of another machine entered, nor a directory it marks. Looks at the
disk, so it is called in the background."
  (let ((marks (getf entry :marks)) (found '()) (whole t))
    (dolist (top (getf entry :places))
      (if (eq :path (getf entry :kind))
          (when (and (not (eq :far (funcall marks top))) (eq :directory (path-kind top :follow nil)))
            (push top found))
          (unless (walk-directory
                   top
                   (lambda (directory relative listed)
                     (let ((place (and listed (concatenate 'string directory (first listed) "/"))))
                       (cond ((null listed)
                              (when (and (string= relative "") (eq :marked (funcall marks directory)))
                                (push directory found))
                              t)
                             ((not (eq :directory (second listed))) nil)
                             ((member directory found :test #'string=) nil)
                             (t (case (funcall marks place)
                                  (:far nil)
                                  (:marked (push place found) nil)
                                  (t t))))))
                   :list (lambda (directory)
                           (values (directory-entries directory :stamps t :links nil :keep-times t)))
                   :no-pseudo t :limit *looked-through-most* :cancel (current-job-cancel))
            (job-check-stop)
            (setf whole nil))))
    (values (sort (remove-duplicates found :test #'string=) #'string<) whole)))

(defun entry-words (entry)
  "What ENTRY, one of EVIDENCE-ENTRIES, marks on disk, or why it is not in force, in
words."
  (case (getf entry :kind)
    (:unread (format nil "cannot be read, every file evidence until it is mended: ~a" (getf entry :why)))
    (:remote "on another machine, looked for as a file there is opened or written")
    (t (handler-case
           (multiple-value-bind (found whole) (entry-directories entry)
             (format nil "~a~:[ (not all looked through)~;~]~@[; ~a~]~@[; ~a~]~@[; ~a~]~{~%    ~a~}"
                     (cond (found (format nil "~:d director~:@p" (length found)))
                           ((getf entry :why))
                           (t "matches nothing"))
                     whole
                     ;; the links in evidence its way goes by, which are not read
                     (and found (getf entry :why))
                     (and (eq :pattern (getf entry :kind))
                          (format nil "a link it matches counts once it has been met~:[~;, and no file of several ~
                                       names is written, as it may match anywhere; give it :within~]"
                                  (getf entry :anywhere)))
                     (and (getf entry :waiting)
                          (format nil "it leads through the drive of ~a, which has not been looked at"
                                  (abbreviated-path (getf entry :waiting))))
                     (mapcar (lambda (path) (escape-controls (abbreviated-path path))) found)))
         ;; an expression given up on is that entry's trouble alone
         (error (condition) (format nil "what it marks cannot be told: ~a" (failure-words condition :said t)))))))

(defun entries-text ()
  "Every entry of *EVIDENCE-DIRECTORIES* with the directories it marks on disk
\(ENTRY-WORDS), as help shows it. Called in the background."
  (handler-case (evidence-entries)
    ((or file-system-error refusal) (condition)
      (format nil "The evidence directories could not be looked for, and nothing is written until they can: ~a~%"
              (failure-words condition :said t)))
    (:no-error (entries)
      (let ((*print-pretty* nil))
        (format nil "Evidence directories: ~:[none (off)~;~:*~:d entr~:@p (*evidence-directories*)~]~%~:{~%~a~%  ~a~%~}"
                (and entries (length entries))
                (loop for entry in entries
                      collect (list (escape-controls (prin1-to-string (getf entry :entry))) (entry-words entry))))))))

(defun describe-entries ()
  "Show in help every entry of *EVIDENCE-DIRECTORIES* and the directories it marks,
looked for in the background."
  (take-in-soon (work-later (current-buffer) "looking for the evidence directories" #'entries-text
                            (lambda (text) (show-help (escape-key-marks text))))
                1/2 "Looking for the evidence directories"))

(define-command evidence-describe (:cursors :once)
  "Say whether the file or directory here is evidence, and by which entry of
*EVIDENCE-DIRECTORIES*: a rimu list's entry on the line, a path written at
point, or the buffer's file; a link is evidence when what it leads to is.
When nothing may be written there for another reason, as for a file another name
of which is in evidence, that is said. Evidence opens safely, and nothing is
written where it is.
With \\[universal-argument], show instead every entry of *EVIDENCE-DIRECTORIES*
with the directories on disk it marks, or why it is not in force, looked for in
the background."
  (let ((path (shown-file (current-buffer) :at-point t)))
    (cond ((prefix-argument) (describe-entries))
          ((null path) (message "Nothing here names a file or directory"))
          ((null tuatara-user:*evidence-directories*)
           (message "No: *evidence-directories* names no directory (off)"))
          (t (multiple-value-bind (directory entry why) (evidence-place path)
               (let ((*print-pretty* nil))
                 (cond (directory
                        (message "Yes: ~a is in the evidence directory ~a (*evidence-directories*: ~s)"
                                 (abbreviated-path path) (abbreviated-path directory) entry))
                       (why (message "Not said to be evidence by its path: ~a, but ~a"
                                     (abbreviated-path path) why))
                       (t (message "No: ~a is in no evidence directory" (abbreviated-path path))))))))))

;;; Copying out

(define-record (copied (:constructor make-copied (from to size original copy directory entry)) (:copier nil))
  "A file copied out of evidence, as the log tells of it."
  (from nil :documentation "The path it was copied from.")
  (to nil :documentation "The path of the copy.")
  (size 0 :documentation "Its size in octets.")
  (original nil :documentation "The SHA-256 of the original.")
  (copy nil :documentation "The SHA-256 of the copy.")
  (directory nil :documentation "The evidence directory it was in.")
  (entry nil :documentation "The entry of *EVIDENCE-DIRECTORIES* that names that."))

(defun log-text (copies directory time &optional left)
  "The log written beside COPIES, each a COPIED, taken into DIRECTORY at TIME (a
universal time): what each was, where from, its size and both sums; then LEFT,
those not copied or not vouched for, each (PATH . WHY), WHY in words said once for
those one after another that have the same. Names are
written as a list shows them (ESCAPE-CONTROLS), so that each line of the log is
one line whatever a name in evidence holds."
  (let ((*print-pretty* nil))
    (with-output-to-string (s)
      (format s "Copied out of evidence by ~a~%When: ~a~%Into: ~a~%Files: ~d~%"
              (version-line) (format-time "%F %T %z" time) (escape-controls directory) (length copies))
      (dolist (copied copies)
        (format s "~%File: ~a~%  From: ~a~%  Evidence directory: ~a (*evidence-directories*: ~a)~%  ~
                   Size: ~:d octets~%  SHA-256 of the original: ~a~%  SHA-256 of the copy:     ~a~%"
                (escape-controls (native-file-name (copied-to copied))) (escape-controls (copied-from copied))
                (escape-controls (copied-directory copied)) (escape-controls (prin1-to-string (copied-entry copied)))
                (copied-size copied) (copied-original copied) (copied-copy copied)))
      (when left
        (format s "~%NOT copied: ~d of ~d~%" (length left) (+ (length left) (length copies)))
        (loop for before = nil then why
              for (path . why) in left
              do (format s "~@[Why: ~a~%~]  ~a~%" (and (not (equal why before)) (escape-controls why))
                         (escape-controls path)))))))

(defun write-log (copies directory time &optional left)
  "Write the log of COPIES, and of those LEFT (LOG-TEXT), in DIRECTORY, a
new file read-only from the start, copied-from-evidence-DATE-TIME.log, with (2)
and so on before its ending when that is taken. It has that name once it is whole
and on the disk. Returns its path."
  (nth-value 1 (call-with-free-file
                directory (format nil "copied-from-evidence-~a.log" (format-time "%Y%m%d-%H%M%S" time))
                (lambda (fd path)
                  (write-octets fd (string-octets (log-text copies directory time left)) :path path))
                :mode #o400 :whole t)))

(defun link-words (path)
  "Why nothing is copied by PATH, in words, when it is or goes by a link that is, or may
be, evidence; else NIL."
  (multiple-value-bind (link reason) (link-in-evidence path)
    (and link (format nil "~a is ~a: copy what it leads to, by its own path" (abbreviated-path link) reason))))

(defun copy-files (pairs directory cancel logged)
  "Copy each of PAIRS, (FROM . TO), checked and kept untrusted as the evidence is
\(COPY-FILES-UNTRUSTED), on the thread calling it. Each is told evidence by where
the file opened really is: one that is not by then stops the copying. It stops
between files when CANCEL's car turns true, and at a link in evidence. Once the
copies are on the disk, those made before a stop or an error too, the log of
them, and of those not copied or gone or changed since, each with why, is written
beside them in DIRECTORY (WRITE-LOG) and LOGGED is called with its path."
  (let ((copies '()) (time (get-universal-time)) (stopped nil) (reasons (make-hash-table :test 'equal)))
    (unwind-protect
         ;; the first error is what ended the copying; one after it tells of copies left out, which have their reasons
         (handler-bind ((error (lambda (condition) (unless stopped (setf stopped (princ-to-string condition))))))
           (copy-files-untrusted
            pairs
            (lambda (from to size sum place)
              (destructuring-bind (evidence entry) place
                (push (make-copied from to size sum sum evidence entry) copies)))
            :cancel cancel
            :left-out (lambda (from to why)
                        (declare (ignore to))
                        (setf (gethash from reasons) why))
            :check (lambda (from real)
                     (multiple-value-bind (evidence entry) (and real (evidence-place real :follow nil))
                       (unless evidence
                         (refuse "~a leads to no evidence directory now (*evidence-directories*): nothing copied"
                                 (abbreviated-path from)))
                       (list evidence entry)))))
      (when copies
        (dolist (copied copies) (setf (gethash (copied-from copied) reasons) :copied))
        (funcall logged (write-log (reverse copies) directory time
                                   (loop for (from . nil) in pairs
                                         for why = (gethash from reasons (or stopped "the copying was stopped"))
                                         unless (eq why :copied) collect (cons from why))))))))

(define-record (evidence-copy (:include job) (:constructor make-evidence-copy (pairs directory)) (:copier nil))
  "Files being copied out of evidence, a job."
  (pairs nil :documentation "The files being copied, each (FROM . TO).")
  (directory nil :documentation "Where the files are copied to.")
  (log nil :documentation "The log written beside the copies, once done."))

(define-job-words evidence-copy
  :doing "Copying out of evidence"
  :description (format nil "Copying ~:d file~:p out of evidence to ~a"
                       (length (evidence-copy-pairs job)) (abbreviated-path (evidence-copy-directory job)))
  :verb "copy them"
  :left-words "the file under way is taken away")

(defmethod job-take-in ((job evidence-copy))
  "Say how many files were copied out, each checked, and where the log is; or why not."
  (rimu-refresh-lists (list (evidence-copy-directory job)) :below t)
  (let ((log (evidence-copy-log job)))
    (if (and log (eq (job-status job) :done))
        (message "Copied ~:d file~:p to ~a, each copy's SHA-256 checked against its original; the log is ~a"
                 (length (evidence-copy-pairs job)) (abbreviated-path (evidence-copy-directory job))
                 (native-file-name log))
        (message "Not all copied: ~a~@[; the log of those copied is ~a~]"
                 (job-ending-words job) (and log (native-file-name log))))))

(defun chosen-files (buffer)
  "The files to copy from BUFFER: the marked ones in a rimu list, or the one on the
line; else the file at point or BUFFER's own (SHOWN-FILE)."
  (if (rimu-list-p buffer)
      (rimu-chosen-paths buffer)
      (let ((path (shown-file buffer :at-point t))) (and path (list path)))))

(defun copies-refusal (pairs directory)
  "Why the copies PAIRS, each (FROM . TO), into DIRECTORY must not start, in words, or
NIL: a TO is there already, as nothing is written over, or two of them have one
file name. Complexity: a look at the disk and at a table for each pair."
  (let ((there '()) (twice '()) (seen (make-hash-table :test 'equal)))
    (loop for (nil . to) in pairs
          for name = (native-file-name to)
          do (when (path-kind to :follow nil) (push name there))
             (when (eql 2 (incf (gethash name seen 0))) (push name twice)))
    (cond (there (format nil "Nothing copied: ~a ~:[is~;are~] in ~a already, and nothing is written over"
                         (names-shown (nreverse there) :most 5 :separator :words) (rest there)
                         (abbreviated-path directory)))
          (twice (format nil "Nothing copied: ~a would be copied to the same place more than once"
                         (names-shown (nreverse twice) :most 5 :separator :words))))))

(defun sources-refusal (paths)
  "Why the files at PATHS are not copied out of evidence, in words, or NIL: one is on
another machine, for which nothing is looked for on the disk here, a link in
evidence, no file, or in no evidence directory. All are told by one look at the
disk."
  (let ((remote (find-if #'remote-name-p paths)))
    (if remote
        (format nil "Nothing copied: ~a is on another machine, and only files on this one are copied out"
                (escape-controls remote))
        (with-places-looked-at-once ()
          (dolist (path paths)
            (let ((link (link-words path)))
              (cond (link (return (format nil "Nothing copied: ~a" link)))
                    ((not (evidence-place path))
                     (return (format nil "~a is in no evidence directory (*evidence-directories*): nothing copied"
                                     (abbreviated-path path))))
                    ((not (eq :regular (path-kind path)))
                     (return (format nil "~a is not a file: only files are copied out (mark the files in a directory)"
                                     (abbreviated-path path)))))))))))

(defun start-copying (paths directory)
  "Copy the files at PATHS into DIRECTORY in the background, or say why not."
  (let* ((directory (slash-ended directory))
         (pairs (mapcar (lambda (path) (cons path (path-join directory (native-file-name path)))) paths))
         (refusal (copies-refusal pairs directory)))
    (if refusal
        (message "~a" refusal)
        (let ((job (make-evidence-copy pairs directory)))
          (start-job-thread job
                            (lambda (job)
                              (copy-files pairs directory (job-cancel job)
                                          (lambda (log) (setf (evidence-copy-log job) log))))
                            :name "tuatara copying out of evidence")
          (message "Copying ~:d file~:p out of evidence to ~a..." (length pairs) (abbreviated-path directory))))))

(define-command evidence-copy-out (:cursors :once)
  "Copy files out of an evidence directory (*EVIDENCE-DIRECTORIES*) to a directory
asked for, which may not be in one: in a rimu list the marked files, or the
one on the line; elsewhere the file at point or the buffer's file, each of
them in an evidence directory. Each copy's SHA-256 is checked against its
original's, and a log beside the copies, copied-from-evidence-DATE-TIME.log,
says of each what it was, where from, its size and both sums, and when.
A file of another account is refused when reading it would change its access
time. A copy is untrusted as its original is, and opens safely; the log is an
ordinary file. Nothing there is written over, and directories are not copied:
their files are. Files on another machine (/ssh:HOST:/path) are not copied
out, and none is copied to one. Copied in the background."
  (let* ((paths (chosen-files (current-buffer))) (refusal (sources-refusal paths)))
    (cond ((null paths) (message "Nothing here to copy out of evidence"))
          (refusal (message "~a" refusal))
          (t (let* ((directory (ask-list-question (read-native-path :end " out of evidence to directory: ")
                                                  (list-question "Copy" "file" paths
                                                                 :the nil
                                                                 :name-of #'native-file-name)
                                                  :writing t))
                    (refusal (and directory (not (remote-name-p directory)) (writing-refusal directory))))
               (cond ((null directory) (message "Nowhere given: nothing copied"))
                     ((remote-name-p directory)
                      (message "~a is on another machine: files are copied out to this one alone"
                               (escape-controls directory)))
                     ((not (eq :directory (path-kind directory)))
                      (message "~a is no directory: nothing copied" (abbreviated-path directory)))
                     (refusal (message "Nothing copied into ~a: ~a" (abbreviated-path directory) refusal))
                     (t (start-copying paths directory))))))))

(dolist (file '("lines" "looks" "ways" "walk" "hashes"))
  (load-package-file (format nil "~a.lisp" file)))

(pushnew 'evidence-sign *mode-line-name-functions*)
