;;;; hashes.lisp --- The hash files of evidence made and verified, and lists of a whole directory.
;;;; Copyright (C) 2026 Michael A Jones.  GPL-3.0-or-later; see LICENSE.
;;;;
;;;; M-x evidence-make-hashes gives each file of an evidence directory a hash
;;;; file in a directory beside it, EVIDENCE-hashes/, or writes one list.
;;;; M-x evidence-verify-hashes checks files against those, or a directory
;;;; against a list. The work is a job: it lists what is there once, which tells
;;;; how much there is, then deals with what it listed, and follows no link. The directory
;;;; and its hash files are gone through side by side (MAP-MET), and what became
;;;; of each thing met is decided in one place (SETTLE), one outcome each, so
;;;; that nothing is passed over and nothing is the same unless it was summed.
;;;; Nothing is written in evidence, no hash file is written over, and a sum
;;;; that is not the one kept is only told. Each run ends in a report of every file
;;;; with its sums, filed in EVIDENCE-reports/ beside the evidence and shown in a
;;;; buffer of its own (Tuatara's MAKE-SUMS-REPORT). Several evidence directories
;;;; are worked on one after another, each listed, summed and reported by itself
;;;; (DO-HASHING), so that nothing of one gets into another's report; only the last
;;;; line in the echo area tells of them together.

(in-package #:evidence)

;;; Signing

(define-package-setting *evidence-sign-reports* nil
  "Whether the report that evidence-make-hashes and evidence-verify-hashes file is
signed with your GnuPG key, in a detached signature beside it, REPORT.sig, which
gpg --verify checks. A signature shows that the report is the one signed, not
when: the time in it is this computer's.
- nil: no signature; the standard.
- t: by your default key.
- a string: by that key, named by its fingerprint, its ID, or all of a user ID,
  its address or its name."
  :values (or (member nil t) string))

;;; What becomes of each file, and the job

(defparameter *outcomes*
  '((:broken "THE LIST IS NOT WHOLE" "THE LIST IS NOT WHOLE" "THE LIST IS NOT WHOLE" nil "~:d list~:p not whole")
    (:changed "~:d CHANGED" "CHANGED: the sum made now is not the one in its hash file, or in the list" "CHANGED")
    (:missing "~:d MISSING" "MISSING: a sum was read, and no file was found" "MISSING")
    (:lost "~:d NOT FOUND, NO SUM READ" "NOT FOUND, and no sum was read to compare with" "NOT FOUND, no sum read")
    (:clash "~:d CONTRADICTED BY THE LIST" "THE LIST CONTRADICTS ITSELF about these" "CONTRADICTED BY THE LIST")
    (:shut "~:d DIRECTOR~:*~[IES~;Y~:;IES~] OF HASH FILES NOT READ" "DIRECTORIES OF HASH FILES THAT WERE NOT READ"
     "NOT READ" "What hash files were in them was not seen."
     "~:d director~:@p of hash files not read")
    (:cut "~:d hash file~:p that cannot be used" "HASH FILES THAT COULD NOT BE USED, left as they are"
     "its hash file could not be used"
     "Check each file some other way before you delete its hash file.")
    (:failed "~:d NOT SUMMED" "NOT SUMMED: the check of these was not completed, for the reason beside each"
     "NOT SUMMED")
    (:empty "~:d director~:@p with no file listed" "Directories chosen, with no file listed in them"
     "no file listed in it" nil "~:d director~:@p with no file listed")
    (:bare "~:d with no hash file found" "No hash file found" "no hash file found"
     "M-x evidence-make-hashes makes hash files.")
    (:unlisted "~:d not in the list" "Not in the list" "not in the list")
    (:stray "~:d among the hash files that are none" "Found among the hash files, and no hash file by name or kind"
     "no hash file" nil
     "~:d among the hash files")
    (:link "~:d link~:p not followed" "Links, not followed" "a link, not followed" nil "~:d link~:p")
    (:other "~:d not a file" "Pipes, sockets and devices, not read" "not a file, not read" nil "~:d other~:p")
    (:out "~:d name~:p leading out" "Names in the list that lead out of the directory, not looked at"
     "not looked at" nil "~:d name~:p leading out")
    (:odd "~:d line~:p not understood" "Lines of the list that give no sum" "no sum" nil
     "~:d line~:p not understood")
    (:made "~:d hash file~:p made" "Hash files made" "hash file made")
    (:summed "~:d summed" "Summed" "summed")
    (:there "~:d with a hash file already" "A hash file was found, and the file was not read" "not read this time")
    (:same "~:d the same" "The same" "Same"))
  "What may become of a file, a hash file or a line of a list, the gravest first, as
MAKE-SUMS-REPORT takes it. Each met or expected has one of them (SETTLE).")

(define-record (filing (:constructor make-filing (report &key reports reports-of top evidence facts known))
                       (:copier nil))
  "One report of the work, on one directory, and what is told in it."
  (report nil :documentation "The report (MAKE-SUMS-REPORT).")
  (reports nil :documentation "The directory the report is filed in.")
  (reports-of nil :documentation "The directory REPORTS was asked for, to be remembered for it, or NIL.")
  (top nil :documentation "The directory the report is for, or NIL before it is known.")
  (evidence nil :documentation "The look for TOP when the work was asked for, or NIL.")
  (moved nil :documentation "Once TOP is found to be that directory no longer, when in the work, :BEFORE, :LISTING
or :END, and the time, in a list.")
  (failure nil :documentation "Why the work on TOP failed, in words, or NIL.")
  (facts '() :documentation "Lines of the report that say what was worked on.")
  (known nil :documentation "True once what is worked on is known to be fit: from then on there is a report.")
  (finished nil :documentation "True once the report is finished.")
  (unfinished nil :documentation "True when the report says NOT FINISHED.")
  (unsigned nil :documentation "True when the report was to be signed and could not be.")
  (lists nil :documentation "The scratch lists of the work on the directory, while it goes on.")
  (expected 0 :documentation "How many files, hash files and lines there are to settle, as they were listed.")
  (listed nil :documentation "True once all of them are counted in EXPECTED.")
  (digests '() :documentation "The digests verified by.")
  (drives '() :documentation "The directories gone through that other drives are mounted on, the latest first."))

(define-record (hashing (:include job) (:constructor make-hashing) (:copier nil))
  "Hash files or a list being made or verified, a job."
  (filings '() :documentation "The reports of the work, in the order they are worked on.")
  (filing nil :documentation "The one of FILINGS that what is met now is told in.")
  (index 0 :documentation "How many of FILINGS come before FILING.")
  (stem "" :documentation "How the name of a filed report begins, as \"evidence-verified\".")
  (doing "" :documentation "What is done, without a path, as \"making hash files\".")
  (words "" :documentation "The same with it, as \"Making the hash files of ~/case/evidence/\".")
  (verb "" :documentation "The same after could not, as \"make the hash files\".")
  (sign *evidence-sign-reports* :documentation "What *EVIDENCE-SIGN-REPORTS* was when the work started.")
  (began (get-universal-time) :documentation "When it began, a universal time.")
  (done (list 0) :documentation "A list whose car counts how much of FILING's work is done, as WEIGHT counts.")
  (total 0 :documentation "How much there is to do for FILING, as WEIGHT counts.")
  (changed nil :documentation "The directory written in, or NIL."))

(define-job-words hashing
  :doing (hashing-doing job)
  :description (hashing-words job)
  :verb (hashing-verb job)
  :left-words "the rest was not looked at"
  :at-exit :finish)

(defmethod job-percent ((job hashing))
  "How much of JOB is done, from 0 to 99 while it runs, each of its reports an equal
part of it."
  (floor (+ (* 100 (hashing-index job)) (running-percent (car (hashing-done job)) (hashing-total job)))
         (max 1 (length (hashing-filings job)))))

(defun weight (size)
  "What a file of SIZE octets counts for in a job's progress: a small one takes the
time of some octets to open."
  (+ size 16384))

(defun call-counting (job size function)
  "Call FUNCTION, which deals with a file of SIZE octets for JOB, and count the file as
done, whether it was read whole or not at all."
  (let* ((done (hashing-done job)) (before (car done)))
    (unwind-protect (funcall function)
      (setf (car done) (+ before (weight size))))))

(defun settle (job name outcome &optional notes told before after)
  "Tell JOB's report at hand what became of one file, hash file or line called NAME,
the one place that does: OUTCOME (*OUTCOMES*), the lines NOTES about it, TOLD the
name to tell it by when that is not NAME, and the sums kept of it before and those
made now, as TELL-SUMS-REPORT takes them."
  (tell-sums-report (filing-report (hashing-filing job)) outcome (or told name)
                    :before before :after after :notes notes))

(defun settled (job)
  "How many files, hash files and lines JOB has settled in the report at hand."
  (loop for (outcome) in *outcomes* sum (sums-report-count (filing-report (hashing-filing job)) outcome)))

(defun signature-fact (sign)
  "The line of a report that says whether it is to be signed, SIGN being what
*EVIDENCE-SIGN-REPORTS* is."
  (if sign
      (format nil "Signature: to be made by ~:[the default key of the one who did this~;~:*the key ~a~], ~
                   in a file beside this one"
              (and (stringp sign) sign))
      "Signature: none was to be made"))

(defun check-evidence (filing at)
  "Look whether the directory FILING's report is for is still the one found when the
work was asked for, and note it in FILING when not; AT is where the work is,
:BEFORE, :LISTING or :END."
  (let ((found (filing-evidence filing)))
    (when (and found (look-found-p found) (not (filing-moved filing)))
      (unless (same-directory-p (filing-top filing) (look-stamp found))
        (setf (filing-moved filing) (list at (get-universal-time)))))))

(defun told-time (time)
  "TIME, a universal time, as a report says it."
  (format-time "%F %T %z" time))

(defun evidence-gone (filing)
  "The first line of the report of FILING when its directory was not found as it was
asked for, or NIL."
  (let ((found (filing-evidence filing)) (moved (filing-moved filing)) (top (filing-top filing)))
    (cond (moved
           (destructuring-bind (at time) moved
             (format nil "THE DIRECTORY ~a WAS NOT FOUND AGAIN ~a, at ~a: it was gone, another was in its place, or it ~
                          could not be looked at. ~a"
                     top
                     (ecase at
                       (:before "before the files were listed")
                       (:listing "while they were listed")
                       (:end "once the files below were gone through"))
                     (told-time time)
                     ;; only one that stood when the listing was done vouches for what was listed
                     (if (eq at :end)
                         "Every sum made in this run is of the very file that was listed while the directory stood there."
                         "What is below is of what was found at that path, which may not be this directory."))))
          ((or (null found) (look-found-p found)) nil)
          ((look-why found)
           (format nil "THE DIRECTORY ~a COULD NOT BE LOOKED AT when this was asked for, at ~a: ~a"
                   top (told-time (look-time found)) (look-why found)))
          (t (format nil "THE DIRECTORY ~a WAS NOT FOUND when this was asked for, at ~a."
                     top (told-time (look-time found)))))))

(defun definition-facts (stem)
  "The lines of a report whose name begins with STEM that say what the words over its
files stand for."
  (let ((verifying (member stem '("evidence-verified" "list-verified") :test #'string=)))
    (append
     (list "A sum is a number worked out from all that is in a file: when the file changes, so does the sum."
           "What the words over the files mean:")
     (and verifying
          (list "CHANGED: the sum made now of the file is not the one in its hash file, or in the list."
                "Same: the sum made now of the file is the one in its hash file, or in the list."))
     (and (not (string= stem "list-written"))
          (list "MISSING: a sum was read, and no file was found at its path when that was looked for."))
     (list (format nil "NOT FOUND: no file was found at the path when that was looked for, and no sum was read to ~
                        compare with. The lines under a name say whether a hash file was found. When none was, ~
                        nothing here shows whether there ever was such a file.")
           "NOT SUMMED: the check of the file was not completed, for the reason beside it."))))

(defun report-facts (job filing)
  "The lines at the head of the report of FILING, one of JOB's: what was worked on, and
what more is to be known of it."
  (append (let ((gone (evidence-gone filing))) (and gone (list gone)))
          (filing-facts filing)
          (and (filing-drives filing)
               (list (format nil "Other drives below it, mounted on: ~a"
                             (names-shown (reverse (filing-drives filing)) :most 20 :name-of #'identity))))
          (let ((weak (remove :sha256 (filing-digests filing))))
            (and weak
                 (list (format nil "~{~a~^ and ~}: these sums show that a file was not damaged by chance. They do ~
                                    not protect against a deliberate change, as another file can be made with ~
                                    the same sum."
                               (sort (mapcar #'digest-name weak) #'string<)))))
          (definition-facts (hashing-stem job))
          (list (signature-fact (hashing-sign job)))))

(defun filing-count (filing outcome)
  "How many FILING's report was told of with OUTCOME."
  (sums-report-count (filing-report filing) outcome))

(defun finish-report (job filing ending)
  "Finish and file the report of FILING, one of JOB's, on the job's thread; ENDING is
why the work did not end done, in words, or NIL."
  (let ((expected (and (filing-listed filing) (filing-expected filing))))
    ;; found gone only at the end, everything listed was gone through
    (when (and (filing-moved filing) (not (eq :end (first (filing-moved filing)))))
      (setf ending (format nil "~@[~a. ~]The directory was not found again" ending)))
    (setf (filing-unfinished filing)
          (and (or ending
                   (and expected
                        (/= expected (loop for (outcome) in *outcomes* sum (filing-count filing outcome)))))
               t))
    (finish-sums-report (filing-report filing)
                        :ending ending
                        :expected expected
                        :facts (report-facts job filing)
                        :directory (filing-reports filing)
                        :name (format nil "~a-~a.txt" (hashing-stem job)
                                      (format-time "%Y%m%d-%H%M%S" (hashing-began job))))
    (setf (filing-finished filing) t)))

(defun do-hashing (job work)
  "Call WORK, a function of JOB, once for each of its reports, on the job's thread,
with that report at hand and scratch lists of its own, then finish and file the
report, once it knew what it works on. What fails in one, in finishing its report
too, leaves the others to be worked on; it is told in its own report, but none is
made when memory ran out. A job asked to stop finishes the rest as not looked at.
The first error is signalled again when all are done."
  (let ((failure nil))
    (flet ((end (filing ending)
             (when (and (filing-known filing) (not (filing-finished filing)))
               (finish-report job filing ending)))
           (failed (condition)
             (setf (filing-failure (hashing-filing job))
                   (if (typep condition 'storage-condition) "memory ran out" (failure-words condition :said t)))
             (unless failure (setf failure condition))))
      (flet ((one (filing)
               (if (and (plusp (hashing-index job)) (car (job-cancel job)))
                   (end filing "Stopped before this directory was listed")
                   (handler-case (with-scratch-lists (lists)
                                   (setf (filing-lists filing) lists)
                                   (funcall work job))
                     ;; no memory for a report either
                     (storage-condition (condition) (failed condition))
                     (serious-condition (condition)
                       (failed condition)
                       (end filing (if (car (job-cancel job))
                                       "Stopped: the rest was not looked at"
                                       (format nil "Could not ~a: ~a" (hashing-verb job)
                                               (failure-words condition :said t)))))
                     (:no-error (&rest values)
                       (declare (ignore values))
                       (end filing nil))))))
        (loop for filing in (hashing-filings job)
              for index from 0
              do (setf (hashing-filing job) filing
                       (hashing-index job) index
                       (hashing-done job) (list 0)
                       (hashing-total job) 0)
                 (handler-case (one filing)
                   (serious-condition (condition) (failed condition))))))
    (when failure (error failure))))

(defun gone-words (filing)
  "That FILING's directory was not found as it was asked for, in a few words, or NIL."
  (cond ((filing-moved filing) "THE DIRECTORY WAS NOT FOUND AGAIN")
        ((evidence-gone filing) "THE DIRECTORY WAS NOT FOUND")))

(defun report-status (filing)
  "What the report of FILING found, in one line, what is wrong with the report first."
  (let ((report (filing-report filing)))
    (format nil "~@[~a, ~]~:[~;NOT FINISHED, ~]~:[~;NOT FILED, ~]~a"
            (gone-words filing)
            (filing-unfinished filing) (not (sums-report-path report))
            (sums-report-words report))))

(defun unreported (filings)
  "Those of FILINGS that have no report, by their directories, and why, as words, or
NIL."
  (let ((none (loop for filing in filings
                    unless (filing-finished filing)
                      collect (format nil "no report of ~a~@[: ~a~]"
                                      (if (filing-top filing) (abbreviated-path (filing-top filing)) "the work")
                                      (filing-failure filing)))))
    (and none (format nil "~{~a~^, ~}" none))))

(defun all-reports-words (filings)
  "The one line that tells of the reports of FILINGS together: the gravest first, how
many files of all of them were told so, then how many directories are not the ones
looked at, how many reports are not finished, not filed and not signed, which have
no report and why, then how many reports there are."
  (let ((shown (remove-if-not #'filing-finished filings)))
    (format nil "~{~a, ~}~d report~:p, one for each evidence directory~:[~; that has one~]"
            (append (loop for (outcome counted) in *outcomes*
                          for count = (loop for filing in shown sum (filing-count filing outcome))
                          when (plusp count) collect (format nil counted count)
                          until (eq outcome :failed))
                    (loop for (words . test) in (list (cons "of a directory not found as asked for" #'evidence-gone)
                                                      (cons "NOT FINISHED" #'filing-unfinished)
                                                      (cons "NOT FILED"
                                                            (lambda (filing)
                                                              (not (sums-report-path (filing-report filing)))))
                                                      (cons "NOT SIGNED" #'filing-unsigned))
                          for count = (count-if test shown)
                          when (plusp count) collect (format nil "~d ~a" count words))
                    (let ((none (unreported filings)))
                      (and none (list none))))
            (length shown) (unreported filings))))

(defun sign-report (job filing then)
  "Sign the filed report of FILING, one of JOB's, when that was asked for, say how it
went and call THEN; only call THEN when it was not asked for."
  (let ((report (filing-report filing)) (sign (hashing-sign job)))
    (flet ((say (signature words)
             (unless signature (setf (filing-unsigned filing) t))
             (message "~a; ~:[NOT SIGNED: ~;signed, ~]~a" (report-status filing) signature words)
             (funcall then)))
      (cond ((null sign) (funcall then))
            ((null (sums-report-path report)) (say nil "the report was not filed"))
            (t (sign-file-detached (sums-report-path report) #'say
                                   :key (and (stringp sign) sign) :sha256 (sums-report-sha256 report)))))))

(defmethod job-take-in ((job hashing))
  "Show the reports of JOB and say what each found, then sign them when that was asked
for; with several, end on one line that tells of them all (ALL-REPORTS-WORDS). Only
say why when there is no report."
  (let* ((all (hashing-filings job)) (filings (remove-if-not #'filing-finished all)))
    (cond (filings
           (rimu-refresh-lists (remove nil (cons (hashing-changed job) (mapcar #'filing-reports filings)))
                               :below t)
           (dolist (filing filings)
             (let ((report (filing-report filing)) (gone (gone-words filing)))
               (show-sums-report report (and gone (format nil "~a, ~a" gone (sums-report-words report))))))
           (let ((left (length filings)))
             (flet ((together ()
                      (when (rest all) (message "~a" (all-reports-words all)))))
               (together)
               (dolist (filing filings)
                 (sign-report job filing (lambda ()
                                           ;; the signatures said after it must not cover it
                                           (when (and (zerop (decf left)) (hashing-sign job)) (together))))))))
          (t (message "~a~@[; ~a~]" (or (job-ending-words job) "Nothing was found")
                      (and (or (rest all) (equal "memory ran out" (filing-failure (first all))))
                           (unreported all)))))))

(defun start-hashing (job work)
  "Start JOB, WORK a function of it, and say so."
  (start-job-thread job (lambda (job) (do-hashing job work)) :name "tuatara hashes of evidence")
  (take-in-soon job 1/2 (hashing-words job)))

(defun look-then (words look then)
  "Call LOOK, which looks at the disk, in the background, WORDS saying what it does,
then THEN with what it gave as a command of its own, which may ask."
  (take-in-soon (work-later (current-buffer) words look
                            (lambda (result) (defer-action (lambda () (funcall then result)))))
                1/2 (format nil "~@(~a~)" words)))

;;; Where hash files and reports are kept

(defun kept-words (kind)
  "What is kept in a place of KIND, :HASHES or :REPORTS, in words."
  (ecase kind (:hashes "hash files") (:reports "reports")))

(defun places-file (kind)
  "The state journal of the directories asked for, of KIND, where that cannot be
written beside the evidence: a line for each, the directory it is kept for, a tab
and the other, both percent-encoded; the last one holds."
  (path-join (private-state-directory "evidence/")
             (ecase kind (:hashes "hash-directories") (:reports "report-directories"))))

(defun places (kind)
  "The directories of KIND remembered, each (TOP . PLACE), the last first."
  (let ((pairs '()))
    (map-state-journal-lines (lambda (line)
                               (let ((tab (position #\Tab line)))
                                 (when tab
                                   (push (cons (percent-decoded (subseq line 0 tab))
                                               (percent-decoded (subseq line (1+ tab))))
                                         pairs))))
                             (places-file kind))
    (remove-duplicates pairs :key #'car :test #'string= :from-end t)))

(defun remember-place (kind top place)
  "Remember that what is of KIND for the directory TOP is kept in PLACE."
  (unless (state-journal-append (places-file kind)
                                (list (format nil "~a~c~a" (percent-encoded top :safe "/-._~") #\Tab
                                              (percent-encoded place :safe "/-._~"))))
    (refuse "where the ~a are kept could not be remembered: another session is writing it" (kept-words kind))))

(defun place-beside (kind top)
  "The directory beside the directory TOP that holds what is of KIND for it:
TOP-hashes/ or TOP-reports/; NIL when there is no such name."
  (let ((name (format nil "~a-~a" (native-file-name top) (ecase kind (:hashes "hashes") (:reports "reports")))))
    (and (string/= top "/") (<= (string-octet-length name) 255)
         (concatenate 'string (parent-path top) name "/"))))

(defun place-kept (kind top)
  "The directory that holds what is of KIND for the directory TOP, where it really is:
the one remembered or else the one beside it. Else three values: NIL; why, in words;
and true when there is, or may be, one that cannot be reached, NIL when there is
none."
  (let* ((remembered (cdr (assoc top (places kind) :test #'string=)))
         (place (or remembered (place-beside kind top))))
    (flet ((lost (words &rest arguments)
             (values nil (apply #'format nil words arguments) t)))
      (handler-case (and place (path-stamp place :follow (and remembered t)))
        (file-system-error (condition)
          (lost "its ~a are looked for in ~a, which cannot be reached: ~a" (kept-words kind) place
                (failure-words condition :said t)))
        (:no-error (stamp)
          (cond ((and stamp (eq :directory (stamp-kind stamp)))
                 (slash-ended (or (real-path-or-parent (string-right-trim "/" place)) place)))
                (remembered (lost "the directory remembered for its ~a, ~a, ~:[was not found~;is no directory~]"
                                  (kept-words kind) place stamp))
                (stamp (lost "~a was found there, and is no directory" (string-right-trim "/" place)))
                (t (values nil (format nil "it has no ~a yet" (kept-words kind)) nil))))))))

(defun sentence (words)
  "WORDS with a capital first, the rest as it is: a path in it keeps its own."
  (concatenate 'string (string-upcase (subseq words 0 1)) (subseq words 1)))

(defun place-made (kind top)
  "The directory to write what is of KIND for the directory TOP in, the one
remembered or the one beside it, made when it is not there; or NIL and why another
is to be asked for, in words, as when the one remembered will not do any more."
  (multiple-value-bind (kept why lost) (place-kept kind top)
    (let ((beside (place-beside kind top)))
      (cond (kept (let ((refusal (place-refusal kind kept top)))
                    (if refusal
                        (values nil (sentence refusal))
                        kept)))
            ((or lost (assoc top (places kind) :test #'string=)) (values nil (sentence why)))
            ((null beside) (values nil "There is no place beside it"))
            (t (handler-case (make-directory (string-right-trim "/" beside))
                 (file-system-error (condition)
                   (values nil (failure-words condition :said t)))
                 (:no-error (made) (declare (ignore made)) beside)))))))

(defun hash-directory-holding (directory)
  "DIRECTORY, a real path, or the one above it that holds hash files, or NIL."
  (loop with kept = (mapcar #'cdr (places :hashes))
        for place = (slash-ended directory) then (parent-path place)
        until (string= place "/")
        do (let ((beside (and (uiop:string-suffix-p place "-hashes/")
                              (concatenate 'string (subseq place 0 (- (length place) 8)) "/"))))
             (when (or (member place kept :test #'string=)
                       (and beside (equal beside (evidence-place beside :follow nil))))
               (return place)))))

(defun check-not-hash-files (directory)
  "Refuse when DIRECTORY, a real path, is one that holds hash files or in one: a list
or a report there would be met as a hash file each time."
  (let ((place (hash-directory-holding directory)))
    (when place
      (refuse "~a holds the hash files of evidence: name a directory outside it" place))))

(defun place-refusal (kind place top)
  "Why what is of KIND for the directory TOP is not to be kept in PLACE, a directory by
where it really is, in words, or NIL: one nothing may be written in, one that holds
those of another directory, or for reports one among hash files. A second value, true
when it holds anything."
  (flet ((real (path) (slash-ended (or (real-path-or-parent (string-right-trim "/" path)) path))))
    (let ((other (car (find (real place) (remove top (places kind) :key #'car :test #'string=)
                            :key (lambda (pair) (real (cdr pair))) :test #'string=)))
          (there (path-kind (string-right-trim "/" place))))
      (cond ((writing-refusal place))
            ((and other (eq kind :hashes)) (format nil "~a holds the hash files of ~a" place other))
            ((and (eq kind :reports) (hash-directory-holding (real place)))
             (format nil "~a holds the hash files of evidence" place))
            ((and there (not (eq there :directory))) (format nil "~a is no directory" place))
            ((and there (not (writable-p place))) (format nil "nothing can be written in ~a" place))
            (t (values nil (and there (directory-entries place) t)))))))

(defun reports-place (directory &key gone)
  "Where the report of work on DIRECTORY is filed: beside the evidence directory it
is in, or else beside it. Three values: the directory; NIL, or why one is to be
asked for, in words, the first value then one that filing there fails with; and the
directory it is for. NIL when DIRECTORY is none, which the work then says; with
GONE, one that is not there is one all the same."
  ;; a link in evidence is not so much as read: that changes its time of access
  (let ((real (and (not (link-in-evidence directory)) (real-path-or-parent directory))))
    (when (and real (member (path-kind real) (if gone '(:directory nil) '(:directory))))
      (let ((top (or (evidence-place (slash-ended real) :follow nil) (slash-ended real))))
        (multiple-value-bind (place why) (place-made :reports top)
          (if place
              (values place nil top)
              (values (or (place-beside :reports top) "/") why top)))))))

(defun evidence-fact (top)
  "The line of a report that names TOP, an evidence directory, and the entry that
says it is one."
  (format nil "Evidence directory: ~a, evidence by the entry ~s of *evidence-directories*"
          top (nth-value 1 (evidence-place top :follow nil))))

(defun directory-facts (top)
  "The lines of a report that say TOP, a directory worked on, is, and where it is in
evidence, that too."
  (let ((evidence (evidence-place top :follow nil)))
    (cons (format nil "Directory: ~a" top) (and evidence (list (evidence-fact evidence))))))

(defun evidence-below (path)
  "Where the file or directory at PATH is in evidence: its evidence directory, a
native name ending in /, and its path from there, a directory's ending in /.
Else NIL and why not, in words; or NIL and :LINK for a link in evidence, which
is not followed."
  (if (link-in-evidence path)
      (values nil :link)
      (let ((real (real-path-or-parent path)))
        (multiple-value-bind (top entry why) (evidence-place (or real path) :follow nil)
          (declare (ignore entry))
          (cond (why (values nil why))
                ((null top) (values nil "it is in no evidence directory (*evidence-directories*)"))
                ;; neither it nor its directory is there: by the name given
                ((null real) (if (uiop:string-prefix-p top path)
                                 (values top (subseq path (length top)))
                                 (values nil "it is not there")))
                ;; the evidence directory itself, not there: all of it, so that its report says so
                ((and (not (path-kind real)) (string= top (slash-ended real))) (values top ""))
                (t (let ((real (if (eq :directory (path-kind real :follow nil)) (slash-ended real) real)))
                     (if (uiop:string-prefix-p top real)
                         (values top (subseq real (length top)))
                         (values nil (format nil "its evidence directory is known as ~a: go by that path"
                                             (abbreviated-path top)))))))))))

(defun list-met (job met)
  "Add MET to what JOB is to gather and write in the report at hand."
  (let ((filing (hashing-filing job)))
    (apply #'scratch-list-add (filing-lists filing) :met (met-path met) (met-kind met) (met-stamp met) (met-why met)
           (look-fields (met-hash met)))
    (incf (filing-expected filing))))

(defun met-of-none (top relative held-by)
  "A MET for RELATIVE, a path from TOP, \"\" for TOP itself, that was chosen and was
not met as the directories were gone through; HELD-BY (MAP-MET) looks for its
hash file."
  (let* ((name (if (string= relative "") "./" relative))
         (now (look (concatenate 'string top relative) :follow (string= relative ""))))
    (if (and (look-found-p now) (eq :directory (stamp-kind (look-stamp now))))
        (make-met (if (string= relative "") name (concatenate 'string relative "/")) :empty)
        (multiple-value-bind (kind why) (if (string= relative "")
                                            (if (look-why now)
                                                (values :unread (look-why now))
                                                (values :gone "not found when looked for"))
                                            (by-name (concatenate 'string top relative)))
          (make-met name kind :why why :hash (and (string/= relative "") (funcall held-by relative)))))))

(defun measure (job top hashes relatives wanted &key chosen)
  "List what JOB has to gather and write in the report at hand, once: what is at or
below RELATIVES in TOP, with the hash files where the look HASHES was for, or NIL
\(MAP-MET); and count how large the files among it are of which WANTED, a function
of a MET called with each, is true. CHOSEN are paths from TOP that were chosen,
\"\" for TOP itself: one that nothing of the evidence was met at or below is listed
too, so that each has a line."
  (check-evidence (hashing-filing job) :before)
  (let ((unmet (make-hash-table :test 'equal)))
    (dolist (relative chosen)
      (setf (gethash (string-right-trim "/" relative) unmet) t))
    (let ((held-by
            (map-met (lambda (met)
                       (job-check-stop)
                       (list-met job met)
                       ;; what is met only among the hash files says nothing of what was chosen
                       (unless (or (zerop (hash-table-count unmet)) (member (met-kind met) '(:stray :shut)))
                         (remhash "" unmet)
                         (loop with path = (string-right-trim "/" (met-path met))
                               for end = (length path) then (position #\/ path :end end :from-end t)
                               while end do (remhash (subseq path 0 end) unmet)))
                       (when (and (funcall wanted met) (eq :file (met-kind met)))
                         (incf (hashing-total job) (weight (stamp-size (met-stamp met))))))
                     top hashes relatives (job-cancel job)
                     (lambda (path) (push path (filing-drives (hashing-filing job)))))))
      (dolist (relative (sort (loop for relative being the hash-keys of unmet collect relative) #'string<))
        (list-met job (met-of-none top relative held-by)))))
  (setf (filing-listed (hashing-filing job)) t)
  (check-evidence (hashing-filing job) :listing))

(defun map-listed (function job)
  "Call FUNCTION with each MET that MEASURE listed for the report at hand of JOB, one
after another, then look whether the evidence directory still stands."
  (map-scratch-list (lambda (path kind stamp why &rest hash)
                      (funcall function (make-met path kind :stamp stamp :why why :hash (apply #'fields-look hash))))
                    (filing-lists (hashing-filing job)) :met)
  (check-evidence (hashing-filing job) :end))

(defun reading-buffer-made ()
  "Octets to read files into, one after another."
  (make-array (* 4 1024 1024) :element-type '(unsigned-byte 8)))

;;; Gathering what there is to know of each thing met, before its lines are written

(defun gather-kept (met)
  "Read the hash file of MET, when it has one."
  (when (eq :file (met-held met))
    (multiple-value-bind (name said unread) (read-hash-file (look-path (met-hash met)) (look-stamp (met-hash met)))
      (if name
          (setf (met-name met) name (met-sum met) said)
          (setf (met-trouble met) said (met-unread met) unread)))))

(defun gather-sums (job top met digests buffer)
  "Sum the file MET in TOP by each of DIGESTS, counted as done in JOB; one that cannot
be read, changed meanwhile, or is not the file that was met ends it."
  (handler-case
      (dolist (digest digests)
        (multiple-value-bind (sum octets made)
            (file-sum (concatenate 'string top (met-path met)) digest
                      :cancel (job-cancel job) :done (hashing-done job) :buffer buffer :same-as (met-stamp met))
          (setf (met-octets met) octets
                (met-made met) (append (met-made met) (list (cons sum made))))))
    ((or file-system-error refusal) (condition)
      (setf (met-failure met) (failure-words condition :said t)))))

;;; Writing the lines of one thing met, from what was gathered alone

(defun what-is-there (met &key (known t))
  "Lines on what is there now in the place of a file, MET. With KNOWN NIL it cannot be
told whether there was ever anything but a link."
  (case (met-kind met)
    (:link (list (if known "a link was found there, which is not followed"
                     "a link was found, which is not followed")))
    (:other (list "what was found there is neither a file nor a directory"))
    (t (and (met-why met) (list (met-why met))))))

(defun kept-before (sum time)
  "SUM, the SHA-256 kept at TIME, a universal time, as a report takes the sums kept
before."
  (list (list :sha256 sum time)))

(defun none-found (look)
  "That no hash file was found, in words, with what LOOK, the one that found none,
asked for."
  (ecase (look-of look)
    (:hash-file (format nil "no hash file found: looked for at ~a" (look-path look)))
    (:directory (format nil "no hash file found: no directory of them was found at ~a" (look-path look)))))

(defun not-a-file (met)
  "What became of MET, no file, or one that cannot be told, where no sum is kept of
it: its outcome and the lines about it."
  (case (met-kind met)
    (:file (values :failed '()))
    ((:link :other) (values (met-kind met) '()))
    (:gone (values :lost (list (or (met-why met) "not found when looked for"))))
    (t (values :failed (list (or (met-why met) "not found when looked for"))))))

(defun judge-unkept (met)
  "What became of MET where no sum was read for it and no file of it can be summed."
  (multiple-value-bind (outcome notes) (not-a-file met)
    (let ((held (met-held met)) (hash (met-hash met))
          ;; a directory has no hash file
          (file (not (uiop:string-suffix-p (met-path met) "/"))))
      (values outcome
              (append notes
                      (and file (eq held :taken)
                           (list (format nil "in the place of its hash file was found ~a" (hash-trouble met))))
                      (and file (eq held :unknown)
                           (list (if (eq :not-looked (look-answer hash))
                                     (format nil "its hash file was not looked for: ~a" (look-why hash))
                                     (format nil "could not look for its hash file ~a: ~a"
                                             (look-path hash) (look-why hash))))))
              nil
              (and file hash (not (member outcome '(:link :other))) (eq :not-found (look-answer hash))
                   (none-found hash))))))

(defun judge-gone-or-not-a-file (met)
  "What became of MET, which has a hash file and of which no file was found to sum:
:MISSING when a sum was read, :LOST when none was, and :FAILED when it could not
be looked for. The line is under the file's name, but under the hash file's where
that name is a long one cut short, and so not known."
  (let* ((path (look-path (met-hash met)))
         (long (nth-value 1 (hash-file-stem (native-file-name path))))
         (unread (eq :unread (met-kind met)))
         (why (what-is-there met)))
    (flet ((trouble (words)
             (values (if unread :failed :lost)
                     (cons words
                           (append (cond (long (list (format nil "the file it stands for, a long name cut short ~
                                                                  here, was not found")))
                                         ((not unread) (list "the file was not found when looked for")))
                                   why))
                     (and long path))))
      (cond ((eq :bad (met-held met))
             (trouble (format nil "its hash file ~a could not be used: ~a" path (hash-trouble met))))
            ((met-unread met)
             (trouble (format nil "its hash file ~a could not be read: ~a" path (met-trouble met))))
            ((null (met-name met)) (trouble (format nil "its hash file ~a: ~a" path (met-trouble met))))
            ((not (and (string= (directory-part (met-name met)) (directory-part (met-path met)))
                       (uiop:string-suffix-p path (concatenate 'string "/" (hash-file-path "" (met-name met))))))
             (trouble (format nil "its hash file ~a names ~a" path (met-name met))))
            (t (values (if unread :failed :missing) why (met-name met)
                       (kept-before (met-sum met) (stamp-modified-time (look-stamp (met-hash met))))
                       (if unread "none made" "none: not found when looked for")))))))

(defun judge-by-sums (met listed time)
  "What became of the file MET, summed, against what LISTED says of it, kept at TIME:
it is :SAME only when every sum agrees, and the size when there is one; :CHANGED
when its sum by one digest is none of those the list gives by it; :FAILED when it
was not summed by each."
  (let* ((size (and (null (rest (listed-sizes listed))) (first (listed-sizes listed))))
         (clash (contradictions listed)) (before (kept-sums listed time)) (octets (met-octets met))
         (sums (mapcar #'car (met-made met))) (after (mapcar #'cdr (met-made met)))
         (changed (loop for (nil . kept) in (listed-sums listed)
                        for sum in sums
                        ;; one of those not shown might be it
                        thereis (not (or (member sum kept :test #'string=) (listed-more listed))))))
    (cond (changed
           (values :changed
                   (append (and size (/= size octets)
                                (list (format nil "its size in the list is ~:d octets, and ~:d were read" size octets)))
                           clash)
                   nil before after))
          ((met-failure met)
           (values :failed (cons (met-failure met) (and after (list "not every sum of it was compared")))
                   nil before (or after "none made")))
          ((null after) (values :failed (list "no sum is kept of it")))
          (clash (values :clash clash nil before after))
          ((and size (/= size octets))
           (values :clash (list (format nil "its sum agrees, and its size does not: ~:d octets in the list, ~:d read"
                                        size octets))
                   nil before after))
          (t (values :same nil nil before after)))))

(defun judge-hashed (met making)
  "What became of MET, gathered with its hash file, as hash files are made, with
MAKING, or verified: its outcome, the lines about it, the name to tell it by, and
the sums before and after, as TELL-SUMS-REPORT takes them."
  (let ((kind (met-kind met)) (held (met-held met))
        (made (cdr (first (met-made met)))))
    (cond ((member kind '(:stray :shut))
           (values kind (what-is-there met) (look-path (met-hash met))))
          ((eq kind :empty) :empty)
          ((eq kind :file)
           (case held
             ((nil) (cond ((met-written met) (values :made nil nil (none-found (met-hash met)) made))
                          ((not making)
                           (values :bare nil nil (none-found (met-hash met)) "none: the file was not read"))
                          (made (values :failed
                                        (list (format nil "no hash file could be written: ~a" (met-failure met)))
                                        nil (none-found (met-hash met)) made))
                          (t (values :failed (list (met-failure met))))))
             ((:bad :taken) (values :cut (list (hash-trouble met))))
             (:unknown (judge-unkept met))
             (t (cond ((met-unread met)
                       (values :failed (list (format nil "its hash file could not be read: ~a" (met-trouble met)))))
                      ((null (met-name met)) (values :cut (list (met-trouble met))))
                      ((string/= (met-name met) (met-path met))
                       (values :cut (list (format nil "it is the hash file of ~a" (met-name met)))))
                      (t (let ((time (stamp-modified-time (look-stamp (met-hash met)))))
                           (if making
                               (values :there nil nil (kept-before (met-sum met) time) "none: the file was not read")
                               (judge-by-sums met (make-listed-file (list (list :sha256 (met-sum met))))
                                              time))))))))
          ((member held '(:file :bad)) (judge-gone-or-not-a-file met))
          (t (judge-unkept met)))))

;;; Making

(defun make-hash-files (job top hashes &optional chosen found)
  "Give each file of the evidence directory TOP without one a hash file in HASHES,
as JOB. One there already is written over by none; when it is not whole, or of
another file, that is told, and so is one whose file is gone. A drive that takes
nothing (DRIVE-REFUSES-P) for 20 files in a row, as when it is full, ends it; a
directory that nothing can be written in is told with each of its files, which
are not summed. None is written where a link put on the way would lead. CHOSEN are
paths from TOP, each with a line in the report whatever has become of it; FOUND is
the look for HASHES made when this was asked for."
  (with-places-looked-at-once ()
    (unless found (setf found (look-at-directory hashes)))
    (measure job top found '("") (lambda (met) (null (met-held met))) :chosen chosen)
    (let ((buffer (reading-buffer-made)) (ready nil) (failed 0) (closed nil)
          (real (slash-ended (or (real-path-or-parent hashes) hashes)))
          (settled (look-stamp found)))
      (labels ((in-place-p ()
                 ;; the directory there at the start, or else the one made here where there was none
                 (cond (settled (same-directory-p hashes settled))
                       ((path-kind (unslashed real)) nil)
                       (t (ensure-directories real)
                          (setf settled (look-stamp (look-at-directory real))))))
               (write-hash-file (met directories)
                 (unless (equal ready directories)
                   (ensure-directories (concatenate 'string real directories))
                   (setf ready directories))
                 (write-new-file (hash-file-path real (met-path met))
                                 (format nil "~a~%" (sum-line (car (first (met-made met))) (met-path met)))
                                 :links nil))
               (write-one (met directories)
                 (handler-case
                     (if (in-place-p)
                         (write-hash-file met directories)
                         (setf (met-failure met)
                               "the directory of hash files is not the one that was there when the run started"))
                   (file-system-error (condition)
                     (let ((directory (concatenate 'string real directories)))
                       (setf (met-failure met) (failure-words condition :said t))
                       (cond ((drive-refuses-p condition) (incf failed))
                             ;; made and gone again: made once more for the next
                             ((and (equal (shiftf ready nil) directories) (null (path-kind directory))))
                             ((not (writable-p directory))
                              (setf closed (cons directories (format nil "nothing could be written in ~a"
                                                                     directory)))))))
                   (:no-error (&rest values)
                     (declare (ignore values))
                     (unless (met-failure met) (setf failed 0 (met-written met) t)))))
               (gather (met)
                 (when (and (eq :file (met-kind met)) (null (met-held met)))
                   (let ((directories (directory-part (met-path met))))
                     (if (equal (car closed) directories)
                         (setf (met-failure met) (cdr closed))
                         (progn (gather-sums job top met '(:sha256) buffer)
                                (when (met-made met) (write-one met directories))))))
                 (gather-kept met)))
        (map-listed (lambda (met)
                      (if (and (eq :file (met-kind met)) (member (met-held met) '(nil :file)))
                          (call-counting job (stamp-size (met-stamp met)) (lambda () (gather met)))
                          (gather-kept met))
                      (multiple-value-call #'settle job (met-path met) (judge-hashed met t))
                      (when (>= failed 20) (refuse "~a; so for 20 files in a row" (met-failure met))))
                    job)))))

(defun write-list (job top directory)
  "Write one list of the files below TOP, a directory, in DIRECTORY, a new file, as
JOB: the SHA-256 of each, and what could not be summed named. The report gives the
list's name and SHA-256, or says that none was written."
  (with-places-looked-at-once ()
    (measure job top nil '("") #'identity)
    (let ((facts (filing-facts (hashing-filing job))) (stamp nil)
          (buffer (reading-buffer-made)) (files 0) (octets 0) (texts '()) (held 0)
          (name (fit-name (format nil "~a-hashes-~a.sha256" (if (string= top "/") "root" (native-file-name top))
                                  (format-time "%Y%m%d-%H%M%S" (hashing-began job))))))
      (flet ((write-all (fd path)
               (flet ((put (text &optional (most 65536))
                        (push text texts)
                        (when (> (incf held (length text)) most)
                          (write-octets fd (string-octets (format nil "~{~a~}" (reverse texts))) :path path)
                          (setf texts '() held 0))))
                 (put (list-heading-text top (hashing-began job)))
                 (map-listed
                  (lambda (met)
                    (let ((relative (met-path met)))
                      (when (eq :file (met-kind met))
                        (call-counting job (stamp-size (met-stamp met))
                                       (lambda () (gather-sums job top met '(:sha256) buffer))))
                      (multiple-value-bind (outcome notes told before after)
                          (cond ((met-made met) (values :summed nil nil nil (cdr (first (met-made met)))))
                                ((eq :file (met-kind met)) (values :failed (list (met-failure met))))
                                (t (not-a-file met)))
                        ;; the list is written outside SETTLE: an error in that is no file's, and ends the work
                        (settle job relative outcome notes told before after)
                        (cond ((eq outcome :summed)
                               (incf files)
                               (incf octets (met-octets met))
                               (put (format nil "# size: ~d~%~a~%" (met-octets met)
                                            (sum-line (car (first (met-made met))) relative))))
                              (t (put (format nil "# not summed: ~a: ~a~%" (escape-controls relative)
                                              (escape-controls (cond (notes (first notes))
                                                                     ((eq outcome :link) "a link, not followed")
                                                                     (t "not a file"))))))))))
                  job)
                 (put (list-end-text files octets (get-universal-time)) 0)
                 (setf stamp (fd-stamp fd path)))))
        (setf (filing-facts (hashing-filing job)) (append facts (list "List written: none")))
        (let ((written (nth-value 1 (call-with-free-file directory name #'write-all :mode #o400 :whole t))))
          (flet ((told (sum)
                   (setf (filing-facts (hashing-filing job))
                         (append facts (list (format nil "List written: ~a" written)
                                             (format nil "SHA-256 of the list: ~a" sum))))))
            ;; named first: it is there whatever comes of summing it
            (told "not made")
            (told (handler-case (file-sum written :sha256 :same-as stamp)
                    ((or file-system-error refusal) (condition)
                      (format nil "not made: ~a" (failure-words condition :said t))))))
          written)))))

;;; Verifying

(defun kept-sums (listed time)
  "The sums LISTED, a LISTED-FILE, keeps, each made at TIME or NIL, as a report takes
the sums kept before."
  (loop for (digest . kept) in (listed-sums listed)
        nconc (loop for sum in kept collect (list digest sum time))))

(defun verify-hash-files (job target)
  "Verify, as JOB, files of one evidence directory against their hash files. TARGET is
a list of that directory; the look for the directory of its hash files; paths from
the first, of files and of directories, ending in /, whose files are all verified;
the full names of the links in it that were chosen; and all the paths chosen, each
with a line in the report."
  (destructuring-bind (top hashes relatives links &optional chosen) target
    (let ((filing (hashing-filing job)) (buffer (reading-buffer-made)))
      (dolist (link links)
        (incf (filing-expected filing))
        (settle job link :link))
      (measure job top hashes relatives (lambda (met) (eq :file (met-held met))) :chosen chosen)
      (setf (filing-digests filing) (list :sha256))
      (map-listed (lambda (met)
                    (gather-kept met)
                    (when (and (eq :file (met-kind met)) (eq :file (met-held met)))
                      (call-counting job (stamp-size (met-stamp met))
                                     (lambda ()
                                       (when (equal (met-name met) (met-path met))
                                         (gather-sums job top met '(:sha256) buffer)))))
                    (multiple-value-call #'settle job (met-path met) (judge-hashed met nil)))
                  job))))

(defun judge-listed (met listed own time path top)
  "What became of MET against LISTED, what the list at PATH says of it, or NIL; OWN is
true of a list Tuatara wrote, kept at TIME."
  (let ((kind (met-kind met)))
    (cond ((and listed (member kind '(:link :other)))
           (let ((outcome (if (or own (eq kind :other)) :missing :failed)))
             (values outcome (what-is-there met :known own) nil (kept-sums listed time)
                     (if (eq outcome :missing) "none: not found when looked for" "none made"))))
          ((not (eq kind :file)) (not-a-file met))
          (listed (judge-by-sums met listed time))
          (t (values :unlisted
                     (and (string= path (concatenate 'string top (met-path met))) (list "it is the list itself"))
                     nil "no sum read: the list does not name it" "none: the file was not read")))))

(defun verify-list (job path top)
  "Verify, as JOB, the files below TOP, a directory, against the list at PATH. The
directory is gone through and each file looked up in the list, so that nothing
the list names is opened by it. Tuatara sums no link, so that one in the place of
a file its own list names was put there since, and the file is missing; a list of
another program may have summed what the link leads to, and nothing is known."
  (let* ((now (look path))
         ;; read once: the sum in the report is of the very octets the list is read from
         (read (cond ((not (look-found-p now)) (refuse "~a is not there any more" path))
                     ((> (stamp-size (look-stamp now)) (heap-budget))
                      (refuse "~a is too long a list for the memory there is" path))
                     (t (file-octets path :follow nil :same-as (look-stamp now)))))
         (filing (hashing-filing job))
         (list (progn
                 (setf (filing-facts filing)
                       (append (filing-facts filing)
                               (list (format nil "SHA-256 of the list: ~a" (octets-sha256 read)))))
                 (read-sum-list
                  read path top
                  (lambda (kind text number)
                    (job-check-stop)
                    (settle job (shorten text) (if (eq kind :long) :failed kind)
                            (append (and (eq kind :long) (list "longer than a path the system opens: not looked for"))
                                    (list (format nil "line ~:d of the list" number))))))))
         (files (sum-list-files list)) (own (sum-list-own list)) (buffer (reading-buffer-made)) (unread '())
         (time (stamp-modified-time (look-stamp now))) (matched 0))
    (setf (filing-digests filing) (sum-list-digests list))
    (when (sum-list-trouble list)
      (settle job path :broken (sum-list-trouble list)))
    (when (zerop (sum-list-count list)) (refuse "~a holds no SHA-256, SHA-1 or MD5 sums" path))
    ;; the lines told already, then what is met, then what the list names and is not met
    (setf (filing-expected filing) (settled job))
    (measure job top nil '("") (lambda (met)
                                 (when (gethash (met-path met) files)
                                   (incf matched))))
    (incf (filing-expected filing) (- (hash-table-count files) matched))
    (map-listed
     (lambda (met)
       (let* ((relative (met-path met)) (listed (gethash relative files)) (kind (met-kind met)))
         (remhash relative files)
         (when (or (eq kind :unread) (and (eq kind :link) (not own)))
           (push (slash-ended relative) unread))
         (when (and listed (eq kind :file))
           (call-counting job (stamp-size (met-stamp met))
                          (lambda () (gather-sums job top met (mapcar #'car (listed-sums listed)) buffer))))
         (multiple-value-call #'settle job relative (judge-listed met listed own time path top))))
     job)
    (settle-not-met job top files time unread)))

(defun settle-not-met (job top files time unread)
  "Settle, for JOB, each file of the table FILES, those of a list, kept at TIME, that
were not met as TOP was gone through: :FAILED when it is below one of UNREAD,
paths ending in / that were not read; else asked for by name (BY-NAME), and
:MISSING when it is gone. Complexity: O(n log n) in both together, as none of
UNREAD is below another, so that a name can only be below the last at or before it
in order."
  (let ((unread (sort unread #'string<)))
    (dolist (relative (sort (loop for relative being the hash-keys of files collect relative) #'string<))
      (job-check-stop)
      (loop while (and (rest unread) (string<= (second unread) relative)) do (pop unread))
      (let ((before (kept-sums (gethash relative files) time)))
        (if (and unread (or (string= "/" (first unread)) (uiop:string-prefix-p (first unread) relative)))
            (settle job relative :failed (list (if (string= "/" (first unread))
                                                   "the directory was not read"
                                                   (format nil "it is below ~a, which was not read" (first unread))))
                    nil before "none made")
            (multiple-value-bind (kind why) (by-name (concatenate 'string top relative))
              (if (eq kind :gone)
                  (settle job relative :missing (and (string/= why "not found when looked for") (list why))
                          nil before "none: not found when looked for")
                  (settle job relative :failed (list why) nil before "none made"))))))))

(defun shorten (text)
  "TEXT, from a list, cut to what the report shows of it."
  (if (> (length text) 200) (concatenate 'string (subseq text 0 200) "...") text))

;;; Commands

(defun paths-here (buffer)
  "The paths a command in BUFFER may be about: the entry on the line, the path at
point or the file shown, then the directory BUFFER lists or stands in."
  (remove nil (list (shown-file buffer :at-point t)
                    (if (rimu-list-p buffer) (rimu-list-directory buffer) (buffer-directory buffer)))))

(defun evidence-here (paths)
  "The evidence directory of the first of PATHS that is in one; or NIL and why the
first of them is in none, in words."
  (with-places-looked-at-once ()
    (let ((reason nil))
      (dolist (path paths (values nil reason))
        (multiple-value-bind (top why) (evidence-below (native (expand-path path)))
          (when top (return top))
          (unless reason
            (setf reason (format nil "~a: ~a" (abbreviated-path path)
                                 (if (eq why :link) "a link in evidence, which is not followed" why)))))))))

(defun ask-for-place (kind top why then declined)
  "Ask for a directory to keep what is of KIND for the directory TOP in, WHY saying in
words why it is not kept beside it, then call THEN with that directory; or
DECLINED with :NOWHERE when none is given, with why it will not do, or with NIL
when you say no."
  (let ((typed (read-native-path (format nil "Keep the ~a in directory: " (kept-words kind))
                                 :writing t
                                 :details (format nil "~a.~%The ~a of ~a are kept in the directory you name, ~
                                                       a new one or the one they are in already, and it is remembered."
                                                  (string-right-trim "." why) (kept-words kind)
                                                  (abbreviated-path top)))))
    (if (null typed)
        (funcall declined :nowhere)
        (look-then "looking at the directory"
                   (lambda ()
                     ;; kept and compared by what it is, not by how it was typed
                     (let ((place (slash-ended (or (real-path-or-parent (string-right-trim "/" typed)) typed))))
                       (multiple-value-bind (refusal held) (place-refusal kind place top)
                         (list place refusal held))))
                     (lambda (answer)
                       (destructuring-bind (place refusal held) answer
                         (cond (refusal (funcall declined refusal))
                               ;; reports are written over by none; what hash files are there may be another's
                               ((and held (eq kind :hashes)
                                     (not (y-or-n-p* (format nil "Keep them in ~a? " (abbreviated-path place))
                                                     :details (format nil "It holds files already. Answer y when they ~
                                                                           are the hash files of ~a."
                                                                      (abbreviated-path top)))))
                                (funcall declined nil))
                               (t (funcall then place)))))))))

(defun with-reports-place (directory then &key gone)
  "Find where the report of work on DIRECTORY is filed, asking for a directory when
none can be written in, then call THEN on the editor's thread with arguments for
MAKE-FILING: where, and the directory it is to be remembered for, when it was
asked for. When the one given will not do, the work goes on and its report says it
is not filed. NIL for DIRECTORY, or one that is none, gives THEN no place: the work
then says what is wrong; with GONE, one that is not there has a place all the same."
  (look-then "looking where to file the report"
             (lambda () (and directory (multiple-value-list (reports-place directory :gone gone))))
             (lambda (found)
               (destructuring-bind (&optional place why top) found
                 (if why
                     (ask-for-place :reports top why
                                    (lambda (asked) (funcall then :reports asked :reports-of top))
                                    (lambda (reason)
                                      (when (stringp reason)
                                        (message "Reports are not kept there: ~a" reason))
                                      (funcall then :reports place)))
                     (funcall then :reports place))))))

(defun new-hashing (title stem places &rest arguments)
  "A job, not started, with a report headed TITLE for each of PLACES, arguments for
MAKE-FILING, filed under a name that begins with STEM; ARGUMENTS for MAKE-HASHING."
  (let ((filings (mapcar (lambda (place) (apply #'make-filing (make-sums-report title *outcomes*) place))
                         places)))
    (apply #'make-hashing :buffer (current-buffer) :filings filings :filing (first filings) :stem stem arguments)))

(defun remember-reports (job)
  "Remember where the reports of the directory at hand of JOB are kept, when that was
asked for. When it cannot be, its report says so."
  (let ((filing (hashing-filing job)))
    (when (filing-reports-of filing)
      (handler-case (progn (ensure-directories (filing-reports filing))
                           (remember-place :reports (filing-reports-of filing) (filing-reports filing)))
        ((or file-system-error refusal) (condition)
          (setf (filing-facts filing)
                (append (filing-facts filing)
                        (list (format nil "Where its reports are kept could not be remembered: ~a"
                                      (failure-words condition :said t))))))))))

(defun start-making (top hashes chosen &key remember found evidence)
  "Make the hash files of the evidence directory TOP in HASHES in the background,
CHOSEN being paths from TOP that were chosen, FOUND what was seen of HASHES
\\(MAP-MET) and EVIDENCE the look for TOP when this was asked for; with REMEMBER,
HASHES is made and remembered as where they are kept."
  (with-reports-place top
    (lambda (&rest place)
      (start-hashing
       (new-hashing "Hash files made of evidence" "hash-files-made"
                    (list (list* :top top :evidence evidence place))
                    :verb "make the hash files"
                    :changed hashes
                    :doing "making hash files"
                    :words (format nil "Making the hash files of ~a" (abbreviated-path top)))
       (lambda (job)
         (when (and remember (path-kind top))
           (ensure-directories hashes)
           (remember-place :hashes top hashes))
         (let ((filing (hashing-filing job)))
           (setf (filing-facts filing)
                 (list (evidence-fact top)
                       (format nil "Directory of the hash files: ~a" hashes)
                       (format nil "The hash file of a file has, under that one, the file's path from the evidence ~
                                    directory, with .sha256 at its end; a name too long for that is cut short there."))
                 (filing-known filing) t))
         (remember-reports job)
         (make-hash-files job top hashes chosen found))))))

(defun ask-to-list (initial)
  "Ask for a directory, INITIAL offered, and for one to write a list of its files in,
and write that."
  (let* ((top (read-native-path "List the files below directory: " :initial initial))
         (directory (and top (read-native-path "Write the list in directory: " :writing t))))
    (if (null directory)
        (message "No directory given: no list written")
        (with-reports-place top
          (lambda (&rest place)
            (start-hashing
             (new-hashing "List of hashes written" "list-written" (list (list* :top top place))
                          :verb "write the list"
                          :changed directory
                          :doing "listing hashes"
                          :words (format nil "Listing the hashes of ~a" (abbreviated-path top)))
             (lambda (job)
               (let ((top (directory-to-read top)) (directory (slash-ended directory)))
                 (setf (filing-top (hashing-filing job)) top
                       (filing-evidence (hashing-filing job)) (look-at-directory top))
                 (when (path-within-p (or (real-path-or-parent directory) directory) top)
                   (refuse "~a is in the directory listed: name one outside it" directory))
                 (check-not-hash-files (or (real-path-or-parent directory) directory))
                 (setf (filing-facts (hashing-filing job)) (directory-facts top)
                       (filing-known (hashing-filing job)) t)
                 (remember-reports job)
                 (write-list job top directory)))))))))

(defun refuse-link (path)
  "Refuse when PATH leads through a link that is, or may be, evidence, or is one."
  (multiple-value-bind (link reason) (link-in-evidence path)
    (when link (refuse "~a is ~a: it is not followed" link reason))))

(defun directory-to-read (path)
  "Where the directory at PATH really is, a native name ending in /; refused when it is
none, or reached by a link in evidence."
  (refuse-link path)
  (let ((real (real-path-or-parent path)))
    (unless (and real (eq :directory (path-kind real))) (refuse "~a is no directory" path))
    (slash-ended real)))

(define-command evidence-make-hashes (:cursors :once)
  "Make a hash file for each file of the evidence directory here
\(*EVIDENCE-DIRECTORIES*) that has none: of the entry or the path at point, the
buffer's file, or the directory listed. They are kept beside the evidence,
never in it: phone/a.jpg in evidence/ has evidence-hashes/phone/a.jpg.sha256,
one line with its SHA-256 as sha256sum writes and checks it. Where nothing can
be written beside the evidence a directory is asked for, and remembered.

Run it again when files were added. No hash file is ever written over, and
those whose file is gone are named, as is a marked file that is gone;
\\[evidence-verify-hashes] tells whether a file has changed.

With \\[universal-argument], write one list instead, of all the files below a
directory asked for, with their sizes, in a directory asked for outside it.

Links are not followed. Done in the background; \\[stop-job] stops it. A report
of every file, with its sums, is then shown and filed, read-only, in
evidence-reports/ beside evidence/, and signed when *EVIDENCE-SIGN-REPORTS* says
so."
  (let* ((paths (paths-here (current-buffer))) (list (prefix-argument))
         (chosen (cons (shown-file (current-buffer) :at-point t) (and (not list) (marked-files (current-buffer))))))
    (look-then "looking for the evidence directory"
               (lambda ()
                 (multiple-value-bind (top why) (evidence-here paths)
                   (cons top (if (and top (not list))
                                 (multiple-value-bind (hashes why) (place-made :hashes top)
                                   (list hashes why (chosen-below top chosen)
                                         (and hashes (look-at-directory hashes)) (look-at-directory top)))
                                 (list nil why)))))
               (lambda (found)
                 (destructuring-bind (top &optional hashes why chosen found evidence) found
                   (cond (list (ask-to-list (or top (first (last paths)))))
                         ((null top)
                          (message "No hash files made: ~a" (or why "nothing here is a file or a directory")))
                         (hashes (start-making top hashes chosen :found found :evidence evidence))
                         (t (ask-for-place
                             :hashes top why
                             (lambda (hashes)
                               (start-making top hashes chosen :remember t :evidence evidence))
                             (lambda (reason)
                               (message "~a" (cond ((eq reason :nowhere) "Nowhere given: no hash files made")
                                                   (t (format nil "No hash files made~@[: ~a~]" reason)))))))))))))

(defun marked-files (buffer)
  "The files chosen in BUFFER, a list of files, or NIL when it is none or has none."
  (handler-case (chosen-files buffer)
    (refusal () '())))

(defun chosen-below (top paths)
  "The paths from TOP, an evidence directory, of those of PATHS that are in it, each
once."
  (let ((chosen '()))
    (with-places-looked-at-once ()
      (dolist (path (remove nil paths) (nreverse chosen))
        (let ((path (native (expand-path path))))
          (multiple-value-bind (at relative) (evidence-below path)
            (cond ((eq relative :link)
                   (when (uiop:string-prefix-p top path)
                     (pushnew (subseq path (length top)) chosen :test #'string=)))
                  ((and at (string= at top))
                   (pushnew relative chosen :test #'string=)))))))))

(defun hash-directory-look (top)
  "The look for the directory of the hash files of the evidence directory TOP, settled
for the run; and why there is none to use, in words, or NIL."
  (multiple-value-bind (hashes why lost) (place-kept :hashes top)
    (let ((where (or hashes (place-beside :hashes top))))
      (values (cond (lost (not-looked :directory (or hashes top) why))
                    (where (handler-case (look-at-directory where)
                             (file-system-error (condition)
                               (not-looked :directory where (failure-words condition :said t)))))
                    (t (not-looked :directory top "there is no place beside it, and none is remembered")))
              why))))

(defun targets-of (paths)
  "What is to be verified for PATHS, one target for each evidence directory, in their
order: a list VERIFY-HASH-FILES takes, and after it the look for the directory.
What is in another of them is verified with it, and one that is not there is told
as such. Refused when one is not in evidence, or none of their evidence
directories has hash files that can be reached. Complexity: O(n log n) in the
paths."
  (let ((targets (make-hash-table :test 'equal)) (none nil))
    (with-places-looked-at-once ()
      (flet ((target (top)
               (or (gethash top targets)
                   (multiple-value-bind (hashes why) (hash-directory-look top)
                     (unless (or (look-found-p hashes) none)
                       (setf none (format nil (substitute-command-keys "~a: ~a (\\[evidence-make-hashes])")
                                          (abbreviated-path top) (or why (look-why hashes)))))
                     (setf (gethash top targets)
                           ;; the hash files, links, paths, and what was seen of the evidence directory
                           (list hashes '() '() (look-at-directory top)))))))
        (dolist (path paths)
          (job-check-stop)
          (multiple-value-bind (top relative) (evidence-below path)
            (cond ((eq relative :link)
                   ;; told in the report of the evidence directory the link is in
                   (let ((above (loop for directory = (parent-path path) then (parent-path directory)
                                      while (link-in-evidence directory)
                                      finally (return (evidence-below directory)))))
                     (unless above (refuse "~a: a link in evidence, which is not followed" (abbreviated-path path)))
                     (push path (second (target above)))))
                  ((null top) (refuse "~a: ~a" (abbreviated-path path) relative))
                  (t (push relative (third (target top)))))))
      (let ((found (sort (loop for top being the hash-keys of targets using (hash-value target)
                               collect (destructuring-bind (hashes links relatives evidence) target
                                         (list top hashes (outermost relatives) (reverse links) (reverse relatives)
                                               evidence)))
                         #'string< :key #'first)))
        (when (notany (lambda (target) (look-found-p (second target))) found) (refuse "~a" none))
        found)))))

(defun hash-files-fact (hashes)
  "The line of a report that says where the hash files were looked for, HASHES being
the look for their directory."
  (case (look-answer hashes)
    (:found (format nil "Hash files looked for in: ~a" (slash-ended (look-path hashes))))
    (:not-found (format nil "Hash files: no directory of them was found when this was asked for: none is remembered, ~
                             and none was at ~a" (slash-ended (look-path hashes))))
    (t (format nil "Hash files: NOT REACHED when looked for: ~a" (look-why hashes)))))

(defun outermost (relatives)
  "RELATIVES, paths, a directory's ending in /, in order, without those twice there or
in another of them. In order, what is in a directory comes right after it."
  (let ((kept '()))
    (dolist (relative (sort (copy-list relatives) #'string<) (nreverse kept))
      (let ((last (first kept)))
        (unless (and last (or (string= last relative) (string= last "")
                              (and (uiop:string-suffix-p last "/") (uiop:string-prefix-p last relative))))
          (push relative kept))))))

(defun ask-to-verify-list (initial)
  "Ask for a list, and for the directory it is about, INITIAL offered or else the one
the list is in, and verify that."
  (let* ((list (read-native-path "Verify against the list: " :kind :file))
         (top (and list (read-native-path "Files of the list are below directory: "
                                          :initial (or initial (parent-path list))))))
    (if (null top)
        (message "~:[No list~;No directory~] given: nothing verified" list)
        (with-reports-place top
          (lambda (&rest place)
            (start-hashing
             (new-hashing "Evidence verified against a list" "list-verified" (list (list* :top top place))
                          :verb "verify the files"
                          :doing "verifying files"
                          :words (format nil "Verifying ~a against ~a" (abbreviated-path top) (native-file-name list)))
             (lambda (job)
               (let ((top (directory-to-read top)))
                 (setf (filing-top (hashing-filing job)) top
                       (filing-evidence (hashing-filing job)) (look-at-directory top))
                 (refuse-link list)
                 (let ((list (or (real-path-or-parent list) list)))
                   (setf (filing-facts (hashing-filing job))
                         (append (directory-facts top) (list (format nil "List: ~a" list)))
                         (filing-known (hashing-filing job)) t)
                   (remember-reports job)
                   (verify-list job list top))))))))))

(defun start-verifying (paths targets places)
  "Verify, against their hash files and in the background, what TARGETS (TARGETS-OF)
say of the files at PATHS; PLACES are where the reports are filed, arguments for
MAKE-FILING, one for each target."
  (start-hashing
   (new-hashing "Evidence verified against its hash files" "evidence-verified" places
                :verb "verify the files"
                :doing "verifying files"
                :words (if (rest paths)
                           (format nil "Verifying ~:d files and directories" (length paths))
                           (format nil "Verifying ~a" (abbreviated-path (first paths)))))
   (lambda (job)
     (remember-reports job)
     (verify-hash-files job (butlast (find (filing-top (hashing-filing job)) targets
                                           :key #'first :test #'string=))))))

(defun place-reports (paths targets &optional places)
  "Find where the report of each of TARGETS is filed, one after another, as each may be
asked for, then verify PATHS; PLACES are those found, the last first, each with the
head of its report."
  (let ((next (nth (length places) targets)))
    (if next
        (destructuring-bind (top hashes relatives links chosen evidence) next
          (declare (ignore relatives links chosen))
          (with-reports-place top
            (lambda (&rest place)
              (look-then "looking for the evidence directory" (lambda () (evidence-fact top))
                         (lambda (fact)
                           (place-reports paths targets
                                          (cons (list* :top top :evidence evidence :known t
                                                       :facts (list fact (hash-files-fact hashes))
                                                       place)
                                                places)))))
            :gone t))
        (start-verifying paths targets (reverse places)))))

(define-command evidence-verify-hashes (:cursors :once)
  "Verify files of evidence against the hash files \\[evidence-make-hashes] made: in
a rimu list the marked files and directories, or the one on the line; elsewhere
the file at point or the buffer's file. Of a directory every file is verified,
and the files that have a hash file and are gone are named. No hash file is
changed.

With \\[universal-argument], verify a directory against a list, both asked for:
one \\[evidence-make-hashes] wrote or one that came with the evidence, of
SHA-256, SHA-1 or MD5 sums as sha256sum, sha1sum and md5sum write them, with
--tag or without. The report says also which files are not in the list. SHA-1
and MD5 do not protect against a deliberate change, and the report says so.

Links are not followed. Done in the background; \\[stop-job] stops it. A report
of every file, with the sum kept and the sum made now, is then shown and filed,
read-only, in evidence-reports/ beside evidence/, and signed when
*EVIDENCE-SIGN-REPORTS* says so. Files of several evidence directories have a
report for each, beside its own evidence. A marked file that is gone is named in
it."
  (let ((paths (if (prefix-argument) (paths-here (current-buffer)) (chosen-files (current-buffer)))))
    (cond ((prefix-argument)
           (look-then "looking for the evidence directory" (lambda () (list (evidence-here paths)))
                      (lambda (found) (ask-to-verify-list (first found)))))
          ((null paths) (message "Nothing here to verify"))
          (t (look-then "looking for the evidence directory"
                        (lambda ()
                          (handler-case (list (targets-of paths))
                            (refusal (condition) (list nil (failure-words condition :said t)))))
                        (lambda (found)
                          (destructuring-bind (targets &optional why) found
                            (if targets
                                (place-reports paths targets)
                                (message "Could not verify the files: ~a" why)))))))))
