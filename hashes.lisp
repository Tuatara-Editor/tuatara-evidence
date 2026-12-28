;;;; hashes.lisp --- The hash files of evidence made and verified, and lists of a whole directory.
;;;; Copyright (C) 2026 Michael A Jones.  GPL-3.0-or-later; see LICENSE.
;;;;
;;;; M-x evidence-make-hashes gives each file of an evidence directory a hash
;;;; file in a directory beside it, EVIDENCE-hashes/, or writes one list.
;;;; M-x evidence-verify-hashes checks files against those, or a directory
;;;; against a list. The work is a job: it goes through the directory twice,
;;;; to know how much there is and to do it, and follows no link. The directory
;;;; and its hash files are gone through side by side (MAP-MET), and what became
;;;; of each thing met is decided in one place (SETTLE), one outcome each, so
;;;; that nothing is passed over and nothing is the same unless it was summed.
;;;; Nothing is written in evidence, no hash file is written over, and a sum
;;;; that is not the one kept is only told.

(in-package #:evidence)

;;; What becomes of each file, and the job

(defparameter *outcomes*
  '((:broken "THE LIST IS NOT WHOLE" "THE LIST IS NOT WHOLE")
    (:changed "~:d CHANGED" "CHANGED: the sum is not the one kept")
    (:missing "~:d MISSING" "MISSING: a sum is kept, and the file is not there")
    (:clash "~:d CONTRADICTED BY THE LIST" "THE LIST CONTRADICTS ITSELF about these")
    (:shut "~:d DIRECTORIES OF HASH FILES NOT READ" "DIRECTORIES OF HASH FILES THAT CANNOT BE READ"
     "Which files had their hash files there cannot be told, nor whether one of them is gone.")
    (:cut "~:d hash files that cannot be used" "HASH FILES THAT CANNOT BE USED, left as they are"
     "Check the file some other way, then delete its hash file: M-x evidence-make-hashes makes it anew.")
    (:failed "~:d NOT SUMMED" "NOT SUMMED, so nothing is known of these")
    (:bare "~:d without a hash file" "Without a hash file" "M-x evidence-make-hashes makes them.")
    (:unlisted "~:d not in the list" "Not in the list")
    (:stray "~:d among the hash files that are none" "Among the hash files, and none")
    (:link "~:d links, not followed" "Links, not followed")
    (:other "~:d not files" "Pipes, sockets and devices, not read")
    (:out "~:d names leading out" "Names in the list that lead out of the directory, not looked at")
    (:odd "~:d lines not understood" "Lines of the list that give no sum")
    (:made "~:d hash files made")
    (:listed "~:d listed")
    (:there "~:d with a hash file already")
    (:same "~:d the same"))
  "What may become of a file, a hash file or a line of a list, the gravest first:
each with the words counting those, the heading they are named under, or NIL for
those only counted, and what to do about them. Each met or expected has one of
them (SETTLE).")

(defparameter *named-most* 100000
  "The most the result names under one heading; it says how many more there are.")

(define-record (pile (:constructor make-pile ()) (:copier nil))
  "Those of one outcome."
  (count 0 :documentation "How many there are.")
  (texts '() :documentation "The lines naming each, the latest first, as many as there was room for.")
  (named 0 :documentation "How many those are.")
  (octets 0 :documentation "The memory they and their part of the result take, about.")
  (full nil :documentation "True once one was not named, as there was no more room."))

(define-record (hashing (:include job) (:constructor make-hashing) (:copier nil))
  "Hash files or a list being made or verified, a job."
  (title "" :documentation "What the result is headed by.")
  (doing "" :documentation "What is done, without a path, as \"making hash files\".")
  (words "" :documentation "The same with it, as \"Making the hash files of ~/case/evidence/\".")
  (verb "" :documentation "The same after could not, as \"make the hash files\".")
  (facts '() :documentation "Lines of the result that say what was worked on.")
  (began (get-universal-time) :documentation "When it began, a universal time.")
  (done (list 0) :documentation "A list whose car counts how much is done, as WEIGHT counts.")
  (total 0 :documentation "How much there is to do, as WEIGHT counts.")
  (met 0 :documentation "How many files, hash files and lines have been settled.")
  (outcomes (make-hash-table) :documentation "The PILE of each outcome (*OUTCOMES*) there was.")
  (room nil :documentation "The octets one pile may take, or NIL until the first is named.")
  (prefix "" :documentation "What stands before a file's path in the result: its directory when there are several.")
  (drives '() :documentation "The directories gone through that other drives are mounted on, the latest first.")
  (digests '() :documentation "The digests verified by.")
  (written nil :documentation "The list written, or NIL.")
  (changed nil :documentation "The directory written in, or NIL.")
  (ending nil :documentation "Why it did not end done, in words, or NIL.")
  (text nil :documentation "The whole result, a rope made on the job's thread, or NIL."))

(define-job-words hashing
  :doing (hashing-doing job)
  :description (hashing-words job)
  :verb (hashing-verb job)
  :left-words "the rest was not looked at")

(defmethod job-percent ((job hashing))
  "How much of JOB is done, from 0 to 99 while it runs."
  (running-percent (car (hashing-done job)) (hashing-total job)))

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

(defun settle (job name function)
  "Decide what became of one file, hash file or line called NAME, the one place that
does: call FUNCTION, which returns its outcome (*OUTCOMES*), lines about it, and
the name to tell it by when that is not NAME; have JOB count it and name it. An
error that it could not be read, or changed meanwhile, is the outcome :FAILED, so
that nothing is passed over. A job asked to stop ends before. Returns the outcome
and the lines."
  (job-check-stop)
  (multiple-value-bind (outcome details told)
      (handler-case (funcall function)
        ((or file-system-error refusal) (condition) (values :failed (list (failure-words condition :said t)))))
    (let ((pile (or (gethash outcome (hashing-outcomes job))
                    (setf (gethash outcome (hashing-outcomes job)) (make-pile))))
          (name (or told name)))
      (incf (hashing-met job))
      (incf (pile-count pile))
      (when (third (assoc outcome *outcomes*))
        (name-in-pile job pile
                      (if (uiop:string-prefix-p "/" name) name (concatenate 'string (hashing-prefix job) name))
                      details)))
    (values outcome details)))

(defun name-in-pile (job pile name details)
  "Have PILE, of JOB, name NAME, with DETAILS, lines about it, unless that is past
what one pile may take: *NAMED-MOST*, or its part of the memory there is. Names
are written as a list shows them (ESCAPE-CONTROLS), each on a line of its own
whatever it holds."
  (let* ((text (format nil "  ~a~%~{    ~a~%~}" (if (string= name "") "." (escape-controls name))
                       (mapcar #'escape-controls details)))
         (text (if (every (lambda (char) (typep char 'base-char)) text) (coerce text 'simple-base-string) text))
         ;; kept here, then once more in the text of the result, of 4 octets a character
         (octets (+ 64 (* (length text) (if (typep text 'base-string) 6 10)))))
    (unless (hashing-room job)
      (setf (hashing-room job) (floor (heap-budget) (length *outcomes*))))
    (if (or (pile-full pile) (>= (pile-named pile) *named-most*)
            (> (incf (pile-octets pile) octets) (hashing-room job)))
        (setf (pile-full pile) t)
        (progn (incf (pile-named pile)) (push text (pile-texts pile))))))

(defun counted (job outcome)
  "How many JOB has settled with OUTCOME."
  (let ((pile (gethash outcome (hashing-outcomes job))))
    (if pile (pile-count pile) 0)))

(defun result-words (job)
  "What JOB found in one line: how many of each outcome, the gravest first."
  (let ((counts (loop for (outcome words) in *outcomes*
                      for count = (counted job outcome)
                      when (plusp count) collect (format nil words count))))
    (if counts (format nil "~{~a~^, ~}" counts) "no file found")))

(defun result-text (job)
  "The whole result of JOB, as its buffer shows it. Complexity: O(what it names), which
SETTLE holds within the memory there is; made on the job's thread."
  (with-output-to-string (s)
    (format s "~a~%~%Begun: ~a~%Ended: ~a~%By: ~a~%~{~a~%~}"
            (hashing-title job) (format-time "%F %T %z" (hashing-began job))
            (format-time "%F %T %z" (get-universal-time)) (version-line)
            (mapcar #'escape-controls (hashing-facts job)))
    (when (hashing-drives job)
      (format s "Other drives gone through, mounted on: ~a~%"
              (names-shown (reverse (hashing-drives job)) :most 20 :name-of #'escape-controls)))
    (format s "Result: ~:[~;NOT FINISHED, ~]~a~%" (hashing-ending job) (result-words job))
    (when (hashing-ending job)
      (format s "~%NOT FINISHED. ~a~%" (escape-controls (hashing-ending job))))
    (let ((weak (remove :sha256 (hashing-digests job))))
      (when weak
        (format s "~%~{~a~^ and ~}: these sums show that a file was not damaged by chance. They do not protect~%~
                   against a deliberate change, as another file can be made with the same sum.~%"
                (sort (mapcar #'digest-name weak) #'string<))))
    (loop for (outcome nil heading hint) in *outcomes*
          for pile = (and heading (gethash outcome (hashing-outcomes job)))
          when pile
            do (format s "~%~a (~:d)~%~@[~a~%~]" heading (pile-count pile) hint)
               (dolist (text (reverse (pile-texts pile))) (write-string text s))
               (when (> (pile-count pile) (pile-named pile))
                 (format s "  and ~:d more, not named here~%" (- (pile-count pile) (pile-named pile)))))))

(defun do-hashing (job work)
  "Call WORK, a function of JOB, on the job's thread, then make the text of the result
there too, however WORK ended, unless it ended before anything was found."
  (flet ((end (words)
           (setf (hashing-ending job) words)
           (unless (and words (zerop (hashing-met job)))
             (setf (hashing-text job) (make-rope (result-text job))))))
    (handler-case (funcall work job)
      ;; no memory left: none for a text either
      (storage-condition (condition) (error condition))
      (serious-condition (condition)
        (end (if (car (job-cancel job))
                 "Stopped: the rest was not looked at"
                 (format nil "Could not ~a: ~a" (hashing-verb job) (failure-words condition :said t))))
        (error condition))
      (:no-error (&rest values) (declare (ignore values)) (end nil)))))

(defmethod job-take-in ((job hashing))
  "Say what JOB found, and show it in a buffer of its own; only say why when it ended
before anything was found."
  (when (hashing-changed job) (rimu-refresh-lists (list (hashing-changed job)) :below t))
  (let ((ending (job-ending-words job)))
    (if (null (hashing-text job))
        (message "~a" (or ending "Nothing was found"))
        (let ((buffer (buffer-in-mode (unique-buffer-name "*Evidence hashes*") 'special-mode)))
          (set-made-text buffer (hashing-text job))
          (display-buffer buffer :at :start)
          (message "~@[~a. ~]~a: ~a~@[; the list is ~a~]" ending (hashing-title job) (result-words job)
                   (and (hashing-written job) (abbreviated-path (hashing-written job))))))))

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

;;; Going through a directory and its hash files, side by side

(define-record (met (:constructor make-met (path kind &key stamp why held hash-stamp trouble)) (:copier nil))
  "Something met in a directory, with its hash file, or a hash file without it."
  (path "" :documentation "Its path from the directory; that of a directory ends in /.")
  (kind :file :documentation "What it is: :FILE, :LINK, :OTHER (a pipe, a socket, a device), :UNREAD (it cannot be
told what is there), :GONE, or among the hash files, its path then from there, :STRAY, none of them, or :SHUT, a
directory of them that cannot be read.")
  (stamp nil :documentation "The stamp of a file as it was met.")
  (why nil :documentation "Why it is :UNREAD, :STRAY or :SHUT, or what else is known of one :GONE, in words, or NIL.")
  (held nil :documentation "Its hash file: NIL for none; :FILE; :BAD when what is there is no use, as a link; :TAKEN
when a directory has its place, which no hash file ever is; :UNKNOWN when it cannot be told whether there is one.")
  (hash-stamp nil :documentation "The stamp of its hash file as it was met, or NIL.")
  (trouble nil :documentation "What is there when that is :BAD or :TAKEN, or why it is :UNKNOWN, in words."))

(defun not-a-file-words (kind)
  "What something of KIND, as DIRECTORY-ENTRIES says it, is, that is no file, in words."
  (case kind
    (:symlink "a link, which is not followed")
    (:directory "a directory")
    (:regular "a file, and no directory")
    (t "neither a file nor a directory")))

(defun map-met (function top hashes relatives cancel &optional (drive #'identity))
  "Call FUNCTION with a MET for each thing in the directory TOP at RELATIVES, paths
from there, none in another, and below those that are a directory's, ending in /,
or \"\" for all; and for each hash file in the directory HASHES, or NIL, whose
file is not there. Both are listed a directory at a time, in step, so that each
thing and each hash file is met once and no more names are held than those of the
directories on the way. A hash file whose file is gone is met whatever has taken
the name of either, a directory too. No link is followed, and a directory opened that is not
the one met before, one put in its place, is told as unread. What cannot be
listed is met itself, :UNREAD or :SHUT. No access time changes where the system
allows. DRIVE is called with the path of each directory another drive is mounted
on. A job asked to stop, or CANCEL's car true, ends it. Complexity: O(n log n) in
what the directories hold; of a single file only it and its hash file are looked at."
  (let ((ways (make-hash-table :test 'equal)))
    (labels
        ((tell (path kind &rest more) (funcall function (apply #'make-met path kind more)))
         (blocked (directories why)
           ;; told once, and the reason of all below
           (tell directories :shut :why why)
           (setf (gethash directories ways)
                 (format nil "~a: ~a" (abbreviated-path (concatenate 'string hashes directories)) why)))
         ;; whether the hash files of a directory can be reached: their directory's stamp, :NONE when it is not there,
         ;; which is not kept, as it may be made meanwhile, or why not, in words
         (way (directories)
           (cond ((null hashes) :none)
                 ((gethash directories ways))
                 (t (let ((above (and (string/= directories "")
                                      (way (directory-part (string-right-trim "/" directories))))))
                      (if (or (stringp above) (eq above :none))
                          above
                          (handler-case
                              ;; the directory of them all may be a link itself, by the name asked for
                              (let ((stamp (path-stamp (concatenate 'string hashes directories)
                                                       :follow (string= directories ""))))
                                (cond ((null stamp) :none)
                                      ((eq :directory (stamp-kind stamp)) (setf (gethash directories ways) stamp))
                                      (t (blocked directories (not-a-file-words (stamp-kind stamp))))))
                            (file-system-error (condition)
                              (blocked directories (failure-words condition :said t)))))))))
         ;; the hash files of a directory, a table of its entries; or NIL and why there is none, as WAY says it
         (hash-files (directories)
           (let ((way (way directories)))
             (if (or (stringp way) (eq way :none))
                 (values nil way)
                 (multiple-value-bind (entries why)
                     (directory-entries (concatenate 'string hashes directories) :stamps t :links nil :same-as way)
                   (if why
                       (values nil (blocked directories why))
                       (let ((table (make-hash-table :test 'equal :size (max 7 (length entries)))))
                         (dolist (entry entries table) (setf (gethash (first entry) table) entry))))))))
         (hash-kind (stamp)
           (cond ((null stamp) (list :held :bad :trouble "it could not be examined"))
                 ((eq :regular (stamp-kind stamp)) (list :held :file :hash-stamp stamp))
                 ((eq :directory (stamp-kind stamp)) (list :held :taken :trouble (not-a-file-words :directory)))
                 (t (list :held :bad :trouble (not-a-file-words (stamp-kind stamp))))))
         ;; the hash file of a single file
         (held-by (relative)
           (let ((way (way (directory-part relative))))
             (cond ((stringp way) (list :held :unknown :trouble way))
                   ((eq way :none) '())
                   (t (handler-case (path-stamp (hash-file-path hashes relative) :follow nil)
                        (file-system-error (condition)
                          (list :held :unknown :trouble (failure-words condition :said t)))
                        (:no-error (stamp) (and stamp (hash-kind stamp))))))))
         (tell-entry (path stamp held)
           (cond ((null stamp) (apply #'tell path :unread :why "it could not be examined" held))
                 ((eq :regular (stamp-kind stamp)) (apply #'tell path :file :stamp stamp held))
                 (t (apply #'tell path (if (eq :symlink (stamp-kind stamp)) :link :other) held))))
         ;; what is in one directory, ENTRIES, with its hash files; GONE, (KIND . WHY), is what those without are
         (pair-up (directories entries gone)
           (multiple-value-bind (table why) (hash-files directories)
             (let ((below (make-hash-table :test 'equal)))
               (loop for (name kind nil nil stamp) in entries
                     do (when table (setf (gethash name below) kind))
                        (unless (eq kind :directory)
                          (let* ((hash-name (hash-file-name name)) (hash (and table (gethash hash-name table))))
                            (when (and hash (not (eq :directory (second hash)))) (remhash hash-name table))
                            (tell-entry (concatenate 'string directories name) stamp
                                        (cond (hash (hash-kind (fifth hash)))
                                              ((stringp why) (list :held :unknown :trouble why)))))))
               (when table
                 (dolist (name (sort (loop for name being the hash-keys of table collect name) #'string<))
                   (tell-left directories name (gethash name table) below gone))))))
         ;; something among the hash files that none of the files there has
         (tell-left (directories name entry below gone)
           (let ((path (concatenate 'string directories name)) (stem (hash-file-stem name))
                 (kind (second entry)) (there (gethash name below)))
             ;; what a directory there has the name of is met with it, but a hash file is that of its own file too
             (cond ((and (eq there :directory) (not (and stem (eq kind :regular)))))
                   ((eq kind :directory)
                    (pair-up (concatenate 'string path "/") '()
                             (if there
                                 (cons :gone (format nil "at ~a there is ~a now" path (not-a-file-words there)))
                                 gone)))
                   (stem (apply #'tell (concatenate 'string directories stem) (car gone)
                                :why (or (cdr gone)
                                         (and (eq :directory (gethash stem below)) "a directory is there now"))
                                (hash-kind (fifth entry))))
                   ;; it may have been a directory of them, or be one
                   ((or (eq kind :symlink) (null (fifth entry)))
                    (blocked (concatenate 'string path "/")
                             (if (fifth entry) (not-a-file-words kind) "it could not be examined")))
                   (t (tell path :stray :why (if (eq kind :regular)
                                                 "its name is no hash file's"
                                                 (not-a-file-words kind)))))))
         (unread (directories why)
           (tell directories :unread :why why)
           (pair-up directories '() (cons :unread (format nil "~a was not read: ~a"
                                                          (if (string= directories "") "the directory" directories)
                                                          why))))
         (one-file (relative)
           (let ((stamp (path-stamp (concatenate 'string top relative) :follow nil)) (held (held-by relative)))
             (if stamp (tell-entry relative stamp held) (apply #'tell relative :gone held))))
         ;; a file whose hash file is there, and whose name a directory asked for has now
         (file-before (relative)
           (let ((held (and (string/= relative "") (held-by relative))))
             (when (eq :file (getf held :held))
               (apply #'tell relative :gone :why "a directory is there now" held))))
         (whole-directory (relative stamp)
           (let ((entering nil) (expected stamp))
             (labels ((told-not-entered ()
                        (when entering
                          (unread (car (shiftf entering nil)) "the system makes up what is in it (as in /proc)")))
                      (listing (directory)
                        (let ((directories (subseq directory (length top))))
                          (multiple-value-bind (entries why)
                              (directory-entries directory :stamps t :links nil :same-as expected)
                            (when why (unread directories why) (return-from listing '()))
                            (pair-up directories entries (list :gone))
                            (loop for entry in entries for (name kind nil nil stamp) = entry
                                  for path = (concatenate 'string directories name "/")
                                  when (eq kind :directory)
                                    if stamp
                                      collect entry
                                      and do (unless (= (stamp-dev expected) (stamp-dev stamp)) (funcall drive path))
                                    else do (unread path "it could not be examined"))))))
               (unless (walk-directory (concatenate 'string top relative)
                                       (lambda (directory below entry)
                                         (declare (ignore directory))
                                         (if (null entry)
                                             (when entering (setf expected (cdr (shiftf entering nil))))
                                             (progn (told-not-entered)
                                                    (setf entering
                                                          (cons (concatenate 'string relative below (first entry) "/")
                                                                (fifth entry))))))
                                       :list #'listing :no-pseudo t :cancel cancel)
                 (job-check-stop))
               (told-not-entered)))))
      (dolist (relative relatives)
        (job-check-stop)
        (let* ((directory-p (or (string= relative "") (uiop:string-suffix-p relative "/")))
               (way (concatenate 'string top (if directory-p relative (directory-part relative))))
               (real (real-path-or-parent (string-right-trim "/" way))))
          (cond ((and real (string/= (slash-ended real) way))
                 (if directory-p
                     (unread relative "it is reached by a link now, which is not followed")
                     (tell relative :unread :why "it is reached by a link now, which is not followed")))
                (directory-p
                 (multiple-value-bind (stamp why)
                     (handler-case (path-stamp way :follow nil)
                       (file-system-error (condition) (values nil (failure-words condition :said t))))
                   (cond ((null stamp) (unread relative (or why "it is not there")))
                         ((eq :directory (stamp-kind stamp))
                          (file-before (string-right-trim "/" relative))
                          (whole-directory relative stamp))
                         (t (unread relative "it is no directory now")))))
                (t (handler-case (one-file relative)
                     (file-system-error (condition)
                       (tell relative :unread :why (failure-words condition :said t)))))))))))

(defun measure (job top hashes relatives wanted)
  "Count what JOB has to do: the files at or below RELATIVES in TOP, with their hash
files in HASHES or NIL, of which WANTED, a function of a MET, is true."
  (map-met (lambda (met)
             (job-check-stop)
             (when (and (eq :file (met-kind met)) (funcall wanted met))
               (incf (hashing-total job) (weight (stamp-size (met-stamp met))))))
           top hashes relatives (job-cancel job)))

(defun sum-of (job top met digest buffer)
  "The sum by DIGEST of the file MET in TOP and how many octets were summed, counted as
done in JOB; BUFFER is what it is read into. An error when it cannot be read,
changed meanwhile, or is not the file that was met."
  (file-sum (concatenate 'string top (met-path met)) digest
            :cancel (job-cancel job) :done (hashing-done job) :buffer buffer :same-as (met-stamp met)))

(defun drive-noted (job)
  "A function that has JOB remember the directory another drive is mounted on."
  (lambda (path) (push (concatenate 'string (hashing-prefix job) path) (hashing-drives job))))

(defun reading-buffer-made ()
  "Octets to read files into, one after another."
  (make-array (* 4 1024 1024) :element-type '(unsigned-byte 8)))

;;; Where hash files are kept

(defun hash-directories-file ()
  "The state journal of the directories asked for, where hash files are kept when
nothing can be written beside the evidence: a line for each, the evidence
directory, a tab and the other, both percent-encoded; the last one holds."
  (path-join (private-state-directory "evidence/") "hash-directories"))

(defun hash-directories ()
  "The directories remembered for hash files, each (EVIDENCE . HASHES), the last
first."
  (let ((pairs '()))
    (map-state-journal-lines (lambda (line)
                               (let ((tab (position #\Tab line)))
                                 (when tab
                                   (push (cons (percent-decoded (subseq line 0 tab))
                                               (percent-decoded (subseq line (1+ tab))))
                                         pairs))))
                             (hash-directories-file))
    (remove-duplicates pairs :key #'car :test #'string= :from-end t)))

(defun remember-hash-directory (top hashes)
  "Remember that the hash files of the evidence directory TOP are kept in HASHES."
  (unless (state-journal-append (hash-directories-file)
                                (list (format nil "~a~c~a" (percent-encoded top :safe "/-._~") #\Tab
                                              (percent-encoded hashes :safe "/-._~"))))
    (refuse "where the hash files are kept could not be remembered: another session is writing it")))

(defun hashes-beside (top)
  "The directory beside the evidence directory TOP that holds its hash files:
EVIDENCE-hashes/; NIL when there is no such name."
  (let ((name (concatenate 'string (native-file-name top) "-hashes")))
    (and (string/= top "/") (<= (string-octet-length name) 255)
         (concatenate 'string (parent-path top) name "/"))))

(defun hashes-kept (top)
  "The directory that holds the hash files of the evidence directory TOP, the one
remembered or else the one beside it; or NIL and why there is none, in words."
  (let ((remembered (cdr (assoc top (hash-directories) :test #'string=))) (beside (hashes-beside top)))
    (cond ((and remembered (eq :directory (path-kind remembered))) remembered)
          (remembered (values nil (format nil "its hash files are kept in ~a, which is not there"
                                          (abbreviated-path remembered))))
          ((and beside (eq :directory (path-kind beside :follow nil))) beside)
          (t (values nil "it has no hash files yet")))))

(defun sentence (words)
  "WORDS with a capital first, the rest as it is: a path in it keeps its own."
  (concatenate 'string (string-upcase (subseq words 0 1)) (subseq words 1)))

(defun hashes-made (top)
  "The directory to make the hash files of the evidence directory TOP in, the one
remembered or the one beside it, made when it is not there; or NIL and why
another is to be asked for, in words."
  (multiple-value-bind (kept why) (hashes-kept top)
    (let ((beside (hashes-beside top)))
      (cond (kept (if (writable-p kept)
                      kept
                      (values nil (format nil "Nothing can be written in ~a" (abbreviated-path kept)))))
            ((assoc top (hash-directories) :test #'string=) (values nil (sentence why)))
            ((null beside) (values nil "There is no place beside it"))
            ((path-kind beside :follow nil)
             (values nil (format nil "~a is there, and no directory" (abbreviated-path beside))))
            (t (handler-case (make-directory (string-right-trim "/" beside))
                 (file-system-error (condition)
                   (values nil (failure-words condition :said t)))
                 (:no-error (made) (declare (ignore made)) beside)))))))

(defun hashes-refusal (hashes top)
  "Why the hash files of the evidence directory TOP are not to be kept in HASHES, a
directory asked for, in words, or NIL: one nothing may be written in, or that
holds those of other evidence. A second value, true when it holds anything."
  (let ((other (car (rassoc hashes (remove top (hash-directories) :key #'car :test #'string=) :test #'string=)))
        (kind (path-kind (string-right-trim "/" hashes))))
    (cond ((writing-refusal hashes))
          (other (format nil "~a holds the hash files of ~a" (abbreviated-path hashes) (abbreviated-path other)))
          ((and kind (not (eq kind :directory))) (format nil "~a is no directory" (abbreviated-path hashes)))
          ((and kind (not (writable-p hashes)))
           (format nil "nothing can be written in ~a" (abbreviated-path hashes)))
          (t (values nil (and kind (directory-entries hashes) t))))))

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
                ((null real) (values nil "it is not there"))
                (t (let ((real (if (eq :directory (path-kind real :follow nil)) (slash-ended real) real)))
                     (if (uiop:string-prefix-p top real)
                         (values top (subseq real (length top)))
                         (values nil (format nil "its evidence directory is known as ~a: go by that path"
                                             (abbreviated-path top)))))))))))

;;; What becomes of a file with a hash file, or of one without the other

(defun kept-sum (hashes met)
  "The SHA-256 the hash file in HASHES of the file MET keeps of it; or NIL and why it
keeps none of it, in words."
  (multiple-value-bind (name said) (read-hash-file (hash-file-path hashes (met-path met)) (met-hash-stamp met))
    (cond ((null name) (values nil said))
          ((string= name (met-path met)) said)
          (t (values nil (format nil "it is the hash file of ~a" name))))))

(defun what-is-there (met &key (known t))
  "Lines on what is there now in the place of a file, MET. With KNOWN NIL it cannot be
told whether there was ever anything but a link."
  (case (met-kind met)
    (:link (list (if known "a link is there now, which is not followed" "a link is there, which is not followed")))
    (:other (list "what is there now is neither a file nor a directory"))
    (t (and (met-why met) (list (met-why met))))))

(defun outcome-without-file (hashes met)
  "What became of the file whose hash file in HASHES is there, MET, and which is not a
file there now or cannot be told: :MISSING, or :FAILED when it could not be looked
for. The line in the hash file tells its name only when that name has this hash
file. One that says nothing is itself the trouble, :CUT, the file named with it.
Values as SETTLE takes them."
  (let* ((path (met-path met)) (hash (hash-file-path hashes path))
         (outcome (if (eq :unread (met-kind met)) :failed :missing))
         (why (what-is-there met)))
    (if (eq :bad (met-held met))
        (values outcome (append why (list (format nil "its hash file cannot be used: ~a" (met-trouble met)))))
        (multiple-value-bind (said trouble) (read-hash-file hash (met-hash-stamp met))
          (cond ((null said)
                 (values :cut (append (list trouble (format nil "~a, which it stands for, was not found" path)) why)
                         hash))
                ((string= (hash-file-path hashes said) hash) (values outcome why said))
                ((nth-value 1 (hash-file-stem (native-file-name hash)))
                 (values :cut (append (list (format nil "it is the hash file of ~a" said)
                                            "the file it stands for, a long name cut short here, was not found")
                                      why)
                         hash))
                (t (values outcome (append why (list (format nil "its hash file is that of ~a, and cannot be used"
                                                             said))))))))))

(defun settle-with-hash-file (job hashes met with-file)
  "Settle, for JOB, what was MET with hash files in HASHES. WITH-FILE, a function of no
arguments giving values as SETTLE takes them, says what became of a file that is
there and whose hash file is a file, or not there."
  (settle job (met-path met)
          (lambda ()
            (let ((kind (met-kind met)) (held (met-held met)))
              (cond ((member kind '(:stray :shut))
                     (values kind (what-is-there met) (concatenate 'string hashes (met-path met))))
                    ((and (eq kind :file) (member held '(nil :file))) (funcall with-file))
                    ((and (eq kind :file) (member held '(:bad :taken))) (values :cut (list (met-trouble met))))
                    ((member held '(:file :bad)) (outcome-without-file hashes met))
                    ;; no hash file is known of: what is there is told as what it is, and missing is nothing
                    (t (multiple-value-bind (outcome details) (if (eq kind :file) :failed (not-a-file-outcome met))
                         (values outcome
                                 (append details
                                         (and (eq held :unknown)
                                              (list (format nil "its hash file cannot be looked for: ~a"
                                                            (met-trouble met)))))))))))))

;;; Making

(defun make-hash-files (job top hashes)
  "Give each file of the evidence directory TOP without one a hash file in HASHES,
as JOB. One there already is written over by none; when it is not whole, or of
another file, that is told, and so is one whose file is gone. A drive that takes
nothing (DRIVE-REFUSES-P) for 20 files in a row, as when it is full, ends it; a
directory that nothing can be written in is told with each of its files, which
are not summed. None is written where a link put on the way would lead."
  (with-places-looked-at-once ()
    (measure job top hashes '("") (lambda (met) (null (met-held met))))
    (let ((buffer (reading-buffer-made)) (ready nil) (failed 0) (why nil) (closed nil)
          (real (slash-ended (or (real-path-or-parent hashes) hashes))))
      (labels ((write-one (relative directories sum)
                 (handler-case
                     (progn
                       (unless (equal ready directories)
                         (ensure-directories (concatenate 'string real directories))
                         (setf ready directories))
                       (write-new-file (hash-file-path real relative) (format nil "~a~%" (sum-line sum relative))
                                       :links nil))
                   (file-system-error (condition)
                     (let ((words (failure-words condition :said t)) (directory (concatenate 'string real directories)))
                       (cond ((drive-refuses-p condition) (incf failed) (setf why words))
                             ;; made and gone again: made once more for the next
                             ((and (equal (shiftf ready nil) directories) (null (path-kind directory))))
                             ((not (writable-p directory))
                              (setf closed (cons directories (format nil "nothing can be written in ~a"
                                                                     (abbreviated-path directory))))))
                       (values :failed (list words))))
                   (:no-error (path) (declare (ignore path)) (setf failed 0) :made)))
               (make-one (met)
                 (let* ((relative (met-path met)) (directories (directory-part relative)))
                   (if (equal (car closed) directories)
                       (values :failed (list (cdr closed)))
                       (write-one relative directories (sum-of job top met :sha256 buffer))))))
        (map-met
         (lambda (met)
           (settle-with-hash-file
            job hashes met
            (lambda ()
              (if (met-held met)
                  (let ((trouble (nth-value 1 (kept-sum hashes met))))
                    (if trouble (values :cut (list trouble)) :there))
                  (call-counting job (stamp-size (met-stamp met)) (lambda () (make-one met))))))
           (when (>= failed 20) (refuse "~a; so for 20 files in a row" why)))
         top hashes '("") (job-cancel job) (drive-noted job))))))

(defun write-list (job top directory)
  "Write one list of the files below TOP, a directory, in DIRECTORY, a new file, as
JOB: the SHA-256 of each, and what could not be summed named."
  (with-places-looked-at-once ()
    (measure job top nil '("") #'identity)
    (let ((buffer (reading-buffer-made)) (files 0) (octets 0) (texts '()) (held 0)
          (name (fit-name (format nil "~a-hashes-~a.sha256" (if (string= top "/") "root" (native-file-name top))
                                  (format-time "%Y%m%d-%H%M%S" (hashing-began job))))))
      (flet ((write-all (fd path)
               (flet ((put (text &optional (most 65536))
                        (push text texts)
                        (when (> (incf held (length text)) most)
                          (write-octets fd (string-octets (format nil "~{~a~}" (reverse texts))) :path path)
                          (setf texts '() held 0))))
                 (put (list-heading-text top (hashing-began job)))
                 (map-met
                  (lambda (met)
                    (let ((relative (met-path met)) (line nil))
                      ;; the list is written outside SETTLE: an error in that is no file's, and ends the work
                      (multiple-value-bind (outcome details)
                          (settle job relative
                                  (lambda ()
                                    (if (eq :file (met-kind met))
                                        (call-counting
                                         job (stamp-size (met-stamp met))
                                         (lambda ()
                                           (multiple-value-bind (sum summed) (sum-of job top met :sha256 buffer)
                                             (incf files)
                                             (incf octets summed)
                                             (setf line (format nil "# size: ~d~%~a~%" summed (sum-line sum relative)))
                                             :listed)))
                                        (not-a-file-outcome met))))
                        (put (or line (format nil "# not summed: ~a: ~a~%" (escape-controls relative)
                                              (escape-controls (cond (details (first details))
                                                                     ((eq outcome :link) "a link, not followed")
                                                                     (t "not a file")))))))))
                  top nil '("") (job-cancel job) (drive-noted job))
                 (put (list-end-text files octets (get-universal-time)) 0))))
        (setf (hashing-written job)
              (nth-value 1 (call-with-free-file directory name #'write-all :mode #o400 :whole t)))
        (setf (hashing-facts job)
              (append (hashing-facts job) (list (format nil "List written: ~a" (hashing-written job)))))))))

(defun not-a-file-outcome (met)
  "What became of MET, no file, or one that cannot be told, where no sum is kept of
it: values as SETTLE takes them."
  (if (member (met-kind met) '(:link :other))
      (met-kind met)
      (values :failed (list (or (met-why met) "it is not there now")))))

;;; Verifying

(defun outcome-by-sums (job top met listed buffer)
  "Verify, for JOB, the file MET in TOP against what LISTED says of it, each digest
summed once: it is :SAME only when every sum agrees, and the size when there is
one; :CHANGED when its sum by one digest is none of those the list gives by it.
Values as SETTLE takes them. An error when it cannot be summed."
  (let ((size (and (null (rest (listed-sizes listed))) (first (listed-sizes listed))))
        (clash (contradictions listed)) (octets nil) (now '()))
    (loop for (digest . kept) in (listed-sums listed)
          do (multiple-value-bind (sum summed) (sum-of job top met digest buffer)
               (setf octets summed)
               (push (format nil "now:  ~a" sum) now)
               ;; one of those not shown might be it
               (unless (or (member sum kept :test #'string=) (listed-more listed))
                 (return-from outcome-by-sums
                   (values :changed
                           (append (mapcar (lambda (sum) (format nil "kept: ~a" sum)) kept) (list (first now))
                                   (and size (/= size octets)
                                        (list (format nil "its size was ~:d octets, and is ~:d" size octets)))
                                   clash))))))
    (cond ((null octets) (values :failed (list "no sum is kept of it")))
          (clash (values :clash (append clash (reverse now))))
          ((and size (/= size octets))
           (values :clash (list (format nil "its sum agrees, and its size does not: ~:d octets in the list, ~:d now"
                                        size octets))))
          (t :same))))

(defun verify-hash-files (job targets)
  "Verify, as JOB, files of evidence against their hash files. TARGETS are lists of an
evidence directory, the directory of its hash files, and paths from the first,
of files and of directories, ending in /, whose files are all verified. With
several targets each file is told by its whole path."
  (loop for (top hashes . relatives) in targets
        do (measure job top hashes relatives (lambda (met) (eq :file (met-held met)))))
  (setf (hashing-digests job) (list :sha256))
  (loop with buffer = (reading-buffer-made)
        for (top hashes . relatives) in targets
        do (when (rest targets) (setf (hashing-prefix job) top))
           (flet ((verify-one (met)
                    (multiple-value-bind (kept trouble) (kept-sum hashes met)
                      (if kept
                          (outcome-by-sums job top met (make-listed-file (list (list :sha256 kept))) buffer)
                          (values :cut (list trouble))))))
             (map-met (lambda (met)
                        (settle-with-hash-file
                         job hashes met
                         (lambda ()
                           (if (met-held met)
                               (call-counting job (stamp-size (met-stamp met)) (lambda () (verify-one met)))
                               :bare))))
                      top hashes relatives (job-cancel job) (drive-noted job)))))

(defun verify-list (job path top)
  "Verify, as JOB, the files below TOP, a directory, against the list at PATH. The
directory is gone through and each file looked up in the list, so that nothing
the list names is opened by it. Tuatara sums no link, so that one in the place of
a file its own list names was put there since, and the file is missing; a list of
another program may have summed what the link leads to, and nothing is known."
  (let* ((list (read-sum-list path top (lambda (kind text)
                                         (settle job (shorten text)
                                                 (lambda ()
                                                   (if (eq kind :long)
                                                       (values :missing (list "no file can have so long a path"))
                                                       kind))))))
         (files (sum-list-files list)) (own (sum-list-own list)) (buffer (reading-buffer-made)) (unread '()))
    (setf (hashing-digests job) (sum-list-digests list))
    (when (sum-list-trouble list)
      (settle job path (lambda () (values :broken (sum-list-trouble list)))))
    (when (zerop (sum-list-count list)) (refuse "~a holds no SHA-256, SHA-1 or MD5 sums" (abbreviated-path path)))
    (measure job top nil '("") (lambda (met) (gethash (met-path met) files)))
    (map-met
     (lambda (met)
       (let* ((relative (met-path met)) (listed (gethash relative files)) (kind (met-kind met)))
         (remhash relative files)
         (when (or (eq kind :unread) (and (eq kind :link) (not own)))
           (push (slash-ended relative) unread))
         (settle job relative
                 (lambda ()
                   (cond ((and listed (member kind '(:link :other)))
                          (values (if (or own (eq kind :other)) :missing :failed) (what-is-there met :known own)))
                         ((not (eq kind :file)) (not-a-file-outcome met))
                         (listed (call-counting job (stamp-size (met-stamp met))
                                                (lambda () (outcome-by-sums job top met listed buffer))))
                         ((string= path (concatenate 'string top relative))
                          (values :unlisted (list "it is the list itself")))
                         (t :unlisted))))))
     top nil '("") (job-cancel job) (drive-noted job))
    (settle-not-met job files unread)))

(defun settle-not-met (job files unread)
  "Settle, for JOB, each file of the table FILES, those of a list that were not met:
:FAILED when it is below one of UNREAD, paths ending in / that were not read, else
:MISSING. Complexity: O(n log n) in both together, as none of UNREAD is below
another, so that a name can only be below the last at or before it in order."
  (let ((unread (sort unread #'string<)))
    (dolist (relative (sort (loop for relative being the hash-keys of files collect relative) #'string<))
      (loop while (and (rest unread) (string<= (second unread) relative)) do (pop unread))
      (settle job relative
              (lambda ()
                (if (and unread (or (string= "/" (first unread)) (uiop:string-prefix-p (first unread) relative)))
                    (values :failed (list (if (string= "/" (first unread))
                                              "the directory was not read"
                                              (format nil "it is below ~a, which was not read" (first unread)))))
                    :missing))))))

(defun shorten (text)
  "TEXT, from a list, cut to what the result shows of it."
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

(defun check-not-hash-files (directory)
  "Refuse when DIRECTORY, a real path, is one that holds hash files or in one: a list
there would be met as a hash file each time."
  (loop with kept = (mapcar #'cdr (hash-directories))
        for place = (slash-ended directory) then (parent-path place)
        until (string= place "/")
        do (let ((beside (and (uiop:string-suffix-p place "-hashes/")
                              (concatenate 'string (subseq place 0 (- (length place) 8)) "/"))))
             (when (or (member place kept :test #'string=)
                       (and beside (equal beside (evidence-place beside :follow nil))))
               (refuse "~a holds the hash files of evidence: name a directory outside it" (abbreviated-path place))))))

(defun start-making (top hashes &key remember)
  "Make the hash files of the evidence directory TOP in HASHES in the background; with
REMEMBER, HASHES is made and remembered as where they are kept."
  (start-hashing (make-hashing :buffer (current-buffer)
                               :title "Hash files made"
                               :verb "make the hash files"
                               :changed hashes
                               :doing "making hash files"
                               :words (format nil "Making the hash files of ~a" (abbreviated-path top))
                               :facts (list (format nil "Evidence directory: ~a" top)
                                            (format nil "Hash files in: ~a" hashes)))
                 (lambda (job)
                   (when remember
                     (ensure-directories hashes)
                     (remember-hash-directory top hashes))
                   (make-hash-files job top hashes))))

(defun ask-for-hashes (top why)
  "Ask for a directory to keep the hash files of the evidence directory TOP in, WHY
saying in words why they are not kept beside it, then make them there."
  (let ((typed (read-native-path "Keep the hash files in directory: "
                                 :writing t
                                 :details (format nil "~a.~%The hash files of ~a are kept in the directory you name, ~
                                                       a new one or the one they are in already, and it is remembered."
                                                  (string-right-trim "." why) (abbreviated-path top)))))
    (if (null typed)
        (message "Nowhere given: no hash files made")
        (let ((hashes (slash-ended typed)))
          (look-then "looking at the directory"
                     (lambda () (multiple-value-list (hashes-refusal hashes top)))
                     (lambda (answer)
                       (destructuring-bind (refusal &optional held) answer
                         (cond (refusal (message "No hash files made: ~a" refusal))
                               ((and held
                                     (not (y-or-n-p* (format nil "Keep them in ~a? " (abbreviated-path hashes))
                                                     :details (format nil "It holds files already. Answer y when they ~
                                                                           are the hash files of ~a."
                                                                      (abbreviated-path top)))))
                                (message "No hash files made"))
                               (t (start-making top hashes :remember t))))))))))

(defun ask-to-list (initial)
  "Ask for a directory, INITIAL offered, and for one to write a list of its files in,
and write that."
  (let* ((top (read-native-path "List the files below directory: " :initial initial))
         (directory (and top (read-native-path "Write the list in directory: " :writing t))))
    (if (null directory)
        (message "No directory given: no list written")
        (let ((job (make-hashing :buffer (current-buffer)
                                 :title "List of hashes written"
                                 :verb "write the list"
                                 :changed directory
                                 :doing "listing hashes"
                                 :words (format nil "Listing the hashes of ~a" (abbreviated-path top)))))
          (start-hashing job
                         (lambda (job)
                           (let ((top (directory-to-read top)) (directory (slash-ended directory)))
                             (when (path-within-p (or (real-path-or-parent directory) directory) top)
                               (refuse "~a is in the directory listed: name one outside it"
                                       (abbreviated-path directory)))
                             (check-not-hash-files (or (real-path-or-parent directory) directory))
                             (setf (hashing-facts job) (list (format nil "Directory: ~a" top)))
                             (write-list job top directory))))))))

(defun refuse-link (path)
  "Refuse when PATH leads through a link that is, or may be, evidence, or is one."
  (multiple-value-bind (link reason) (link-in-evidence path)
    (when link (refuse "~a is ~a: it is not followed" (abbreviated-path link) reason))))

(defun directory-to-read (path)
  "Where the directory at PATH really is, a native name ending in /; refused when it is
none, or reached by a link in evidence."
  (refuse-link path)
  (let ((real (real-path-or-parent path)))
    (unless (and real (eq :directory (path-kind real))) (refuse "~a is no directory" (abbreviated-path path)))
    (slash-ended real)))

(define-command evidence-make-hashes (:cursors :once)
  "Make a hash file for each file of the evidence directory here
\(*EVIDENCE-DIRECTORIES*) that has none: of the entry or the path at point, the
buffer's file, or the directory listed. They are kept beside the evidence,
never in it: phone/a.jpg in evidence/ has evidence-hashes/phone/a.jpg.sha256,
one line with its SHA-256 as sha256sum writes and checks it. Where nothing can
be written beside the evidence a directory is asked for, and remembered.

Run it again when files were added. No hash file is ever written over, and
those whose file is gone are named; \\[evidence-verify-hashes] tells whether a
file has changed.

With \\[universal-argument], write one list instead, of all the files below a
directory asked for, with their sizes, in a directory asked for outside it.

Links are not followed. What could not be read is named in the result, which
\\[write-file] keeps. Done in the background; \\[stop-job] stops it."
  (let ((paths (paths-here (current-buffer))) (list (prefix-argument)))
    (look-then "looking for the evidence directory"
               (lambda ()
                 (multiple-value-bind (top why) (evidence-here paths)
                   (cons top (if (and top (not list)) (multiple-value-list (hashes-made top)) (list nil why)))))
               (lambda (found)
                 (destructuring-bind (top &optional hashes why) found
                   (cond (list (ask-to-list (or top (first (last paths)))))
                         ((null top)
                           (message "No hash files made: ~a" (or why "nothing here is a file or a directory")))
                         (hashes (start-making top hashes))
                         (t (ask-for-hashes top why))))))))

(defun targets-of (paths)
  "What VERIFY-HASH-FILES is to verify for PATHS, two values: its targets, and the
paths that are links in evidence. What is in another of them is verified with it.
Refused when one is not in evidence, or its hash files are not there. Complexity:
O(n log n) in the paths."
  (let ((targets (make-hash-table :test 'equal)) (links '()))
    (with-places-looked-at-once ()
      (dolist (path paths)
        (job-check-stop)
        (multiple-value-bind (top relative) (evidence-below path)
          (cond ((eq relative :link) (push path links))
                ((null top) (refuse "~a: ~a" (abbreviated-path path) relative))
                (t (unless (gethash top targets)
                     (multiple-value-bind (hashes why) (hashes-kept top)
                       (unless hashes
                         (refuse (substitute-command-keys "~a: ~a (\\[evidence-make-hashes])")
                                 (abbreviated-path top) why))
                       (setf (gethash top targets) (list hashes))))
                   (push relative (cdr (gethash top targets))))))))
    (values (sort (loop for top being the hash-keys of targets using (hash-value target)
                        collect (list* top (first target) (outermost (rest target))))
                  #'string< :key #'first)
            (reverse links))))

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
        (start-hashing (make-hashing :buffer (current-buffer)
                                     :title "Verified against a list"
                                     :verb "verify the files"
                                     :doing "verifying files"
                                     :words (format nil "Verifying ~a against ~a" (abbreviated-path top)
                                                    (native-file-name list)))
                       (lambda (job)
                         (let ((top (directory-to-read top)))
                           (refuse-link list)
                           (let ((list (or (real-path-or-parent list) list)))
                             (setf (hashing-facts job)
                                   (list (format nil "Directory: ~a" top) (format nil "List: ~a" list)
                                         (format nil "SHA-256 of the list: ~a" (file-sum list :sha256))))
                             (verify-list job list top))))))))

(define-command evidence-verify-hashes (:cursors :once)
  "Verify files of evidence against the hash files \\[evidence-make-hashes] made: in
a rimu list the marked files and directories, or the one on the line; elsewhere
the file at point or the buffer's file. Of a directory every file is verified,
and the files that have a hash file and are gone are named. The result says
which files are the same, which have changed, with both sums, and which have no
hash file. No hash file is changed.

With \\[universal-argument], verify a directory against a list, both asked for:
one \\[evidence-make-hashes] wrote or one that came with the evidence, of
SHA-256, SHA-1 or MD5 sums as sha256sum, sha1sum and md5sum write them, with
--tag or without. The result says also which files are not in the list. SHA-1
and MD5 do not protect against a deliberate change, and the result says so.

Links are not followed. \\[write-file] in the result keeps it beside the case.
Done in the background; \\[stop-job] stops it."
  (let ((paths (if (prefix-argument) (paths-here (current-buffer)) (chosen-files (current-buffer)))))
    (cond ((prefix-argument)
           (look-then "looking for the evidence directory" (lambda () (list (evidence-here paths)))
                      (lambda (found) (ask-to-verify-list (first found)))))
          ((null paths) (message "Nothing here to verify"))
          (t (start-hashing
              (make-hashing :buffer (current-buffer) :title "Verified against hash files" :verb "verify the files"
                            :doing "verifying files"
                            :words (if (rest paths)
                                       (format nil "Verifying ~:d files and directories" (length paths))
                                       (format nil "Verifying ~a" (abbreviated-path (first paths)))))
              (lambda (job)
                (multiple-value-bind (targets links) (targets-of paths)
                  (setf (hashing-facts job)
                        (loop for (top hashes) in targets
                              collect (format nil "Evidence directory: ~a" top)
                              collect (format nil "Hash files in: ~a" hashes)))
                  (dolist (link links) (settle job link (lambda () :link)))
                  (verify-hash-files job targets))))))))
