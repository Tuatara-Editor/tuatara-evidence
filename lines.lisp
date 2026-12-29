;;;; lines.lisp --- The lines sha256sum writes: hash files, a file each, and lists of a whole directory.
;;;; Copyright (C) 2026 Michael A Jones.  GPL-3.0-or-later; see LICENSE.
;;;;
;;;; A hash file holds one line, SUM  PATH, the path from the evidence
;;;; directory, and is whole when that line ends in a newline. A list holds one
;;;; for each file; Tuatara's own says each file's size in a comment before it,
;;;; which sha256sum passes over, and ends in a comment counting them. A list
;;;; may come from anyone: its lines are only read, and what they name is looked
;;;; up among the files found, never opened.

(in-package #:evidence)

;;; A line

(defparameter *digests* '((:sha256 "SHA-256" 64 "SHA256" "SHA2-256") (:sha1 "SHA-1" 40 "SHA1") (:md5 "MD5" 32 "MD5"))
  "The digests a list may be in: each with its name, how many hex digits its sums
have, and the words a tagged line (SHA256 (name) = sum) says it by.")

(defun digest-name (digest)
  "The name of DIGEST, as SHA-256 for :SHA256."
  (second (assoc digest *digests*)))

(defparameter *escaped-in-names* '((#\\ . #\\) (#\Newline . #\n) (#\Return . #\r))
  "The characters sha256sum writes in a name as a backslash and a letter.")

(defun sum-line (sum relative)
  "The line, without its end, that sha256sum writes of a file: SUM, two spaces and
RELATIVE, its path. When that holds a backslash or a line end, each is written
with a backslash and the line begins with one."
  (let ((name (if (string= relative "-") "./-" relative))) ; - alone is what sha256sum calls its input
    (if (find-if (lambda (char) (assoc char *escaped-in-names*)) name)
        (with-output-to-string (out)
          (format out "\\~a  " sum)
          (loop for char across name
                for escaped = (cdr (assoc char *escaped-in-names*))
                do (when escaped (write-char #\\ out))
                   (write-char (or escaped char) out)))
        (format nil "~a  ~a" sum name))))

(defun name-unescaped (text)
  "The name TEXT stands for in a line that begins with a backslash, or NIL when a
backslash in it stands before anything else than sha256sum writes there."
  (if (find #\\ text)
      (with-output-to-string (out)
        (loop with i = 0
              while (< i (length text))
              do (let ((char (char text i)))
                   (when (char= char #\\)
                     (setf char (or (car (rassoc (and (< (incf i) (length text)) (char text i)) *escaped-in-names*))
                                    (return-from name-unescaped nil))))
                   (write-char char out)
                   (incf i))))
      text))

(defun sum-digest (text start end)
  "The digest whose sums have as many digits as TEXT has from START below END, all
of them hex, or NIL."
  (and (loop for i from start below end always (find (char text i) "0123456789abcdefABCDEF"))
       (first (find (- end start) *digests* :key #'third))))

(defun read-sum-line (line)
  "What LINE of a list says, three values: the digest, the sum in small letters and
the file's name as written; or NIL when it is no line sha256sum, sha1sum or
md5sum writes, tagged (SHA256 (name) = sum) or not. A carriage return at its
end, as Windows ends lines, is no part of it."
  (let* ((end (if (uiop:string-suffix-p line (string #\Return)) (1- (length line)) (length line)))
         (escaped (and (plusp end) (char= (char line 0) #\\)))
         (start (if escaped 1 0))
         (space (or (position #\Space line :start start :end end) end))
         (digest (sum-digest line start space))
         (sum nil) (name nil))
    (if digest
        ;; two spaces, or a space and * of a file read as binary
        (when (and (< (+ space 2) end) (find (char line (1+ space)) " *"))
          (setf sum (subseq line start space) name (subseq line (+ space 2) end)))
        (let* ((open (position #\( line :start start :end end))
               (close (and open (search ")" line :from-end t :start2 open :end2 end)))
               (sum-start (and close (position-if-not (lambda (char) (find char " =")) line
                                                      :start (1+ close) :end end)))
               (word (and open (string-right-trim " " (subseq line start open)))))
          (when (and sum-start (find #\= line :start close :end sum-start) (< (1+ open) close))
            (setf digest (sum-digest line sum-start end))
            (when (and digest (member word (cdddr (assoc digest *digests*)) :test #'string=))
              (setf sum (subseq line sum-start end) name (subseq line (1+ open) close))))))
    (let ((name (and name (if escaped (name-unescaped name) name))))
      (and name (values digest (string-downcase sum) name)))))

(defun path-below (name directory)
  "NAME, a path a list gives, as a path from DIRECTORY, a native name ending in /,
told by its text alone; or NIL when it leads out of there: it has .. in it, or
is a path from the root that is not DIRECTORY's own."
  (let ((name (if (uiop:string-prefix-p directory name) (string-left-trim "/" (subseq name (length directory))) name)))
    (cond ((or (uiop:string-prefix-p "/" name) (member name '("." "..") :test #'string=)) nil)
          ;; as most are, taken as it is
          ((notany (lambda (part) (search part name)) '("./" "//" "/.")) (and (string/= name "") name))
          (t (let ((parts (remove-if (lambda (part) (member part '("" ".") :test #'string=))
                                     (uiop:split-string name :separator "/"))))
               (and parts (not (member ".." parts :test #'string=))
                    (format nil "~{~a~^/~}" parts)))))))

;;; Hash files

(defun hash-file-name (name)
  "The name of the hash file of a file called NAME: NAME.sha256, or, where that is
longer than a name may be, NAME cut short, ~ and 16 digits of the SHA-256 of the
whole name, then .sha256."
  (if (<= (string-octet-length name) 248)
      (concatenate 'string name ".sha256")
      (format nil "~a~~~a.sha256" (fit-name name :most 231) (subseq (octets-sha256 (string-octets name)) 0 16))))

(defun directory-part (relative)
  "The directories of RELATIVE, a path from a directory, ending in /; \"\" for none."
  (subseq relative 0 (1+ (or (position #\/ relative :from-end t :end (max 0 (1- (length relative)))) -1))))

(defun hash-file-path (hashes relative)
  "The path of the hash file, in the directory HASHES, of the file at RELATIVE, its
path from the evidence directory."
  (let ((directories (directory-part relative)))
    (concatenate 'string hashes directories (hash-file-name (subseq relative (length directories))))))

(defun hash-file-stem (name)
  "The name of the file a hash file called NAME is of, or NIL when no hash file is
called so. A second value, true when it may be a long name cut short, which only
the line in the hash file tells whole."
  (let ((end (- (length name) 7)))
    (when (and (plusp end) (uiop:string-suffix-p name ".sha256"))
      (values (subseq name 0 end)
              (and (> end 17) (> (string-octet-length name) 240) (char= #\~ (char name (- end 17)))
                   (loop for i from (- end 16) below end always (digit-char-p (char name i) 16)))))))

(defun read-hash-file (path stamp)
  "What the hash file at PATH, met with STAMP, says: the path of its file from the
evidence directory, and its SHA-256. Else NIL and why it says nothing, in words, and
as a third value true when it could not be read."
  (handler-case
      (let* ((text (octets-string (file-octets path :limit 32768 :follow nil :same-as stamp)))
             (end (position #\Newline text)))
        (if (null end)
            (values nil "it is cut short")
            (multiple-value-bind (digest sum name) (read-sum-line (subseq text 0 end))
              (let ((relative (and name (path-below name "./"))))
                (if (and (eq digest :sha256) relative (= end (1- (length text))))
                    (values relative sum)
                    (values nil "it is not one line of a SHA-256 and a name"))))))
    (file-system-error (condition) (values nil (failure-words condition :said t) t))))

;;; Lists

(defparameter *list-heading* "# Tuatara hash list 1:"
  "How a list Tuatara wrote begins.")

(defparameter *longest-line* 65536
  "The most octets a line of a list may have.")

(defun list-heading-text (directory time)
  "The first lines of a list of the files below DIRECTORY, begun at TIME, a
universal time."
  (format nil "~a the SHA-256 of each file below a directory~%~
               # Directory: ~a~%# Begun: ~a~%# By: ~a~%~
               # To check it: cd to the directory, then sha256sum -c LIST~%"
          *list-heading* (escape-controls directory) (format-time "%F %T %z" time) (version-line)))

(defun list-end-text (files octets time)
  "The last line of a list of FILES files of OCTETS octets together, ended at TIME:
without it the list is cut short."
  (format nil "# End: ~d files, ~d octets, ~a~%" files octets (format-time "%F %T %z" time)))

(defparameter *longest-name* 4096
  "The most octets the path of a file may have: the system opens no longer one.")

(defparameter *contradictions-most* 20
  "The most different sums by one digest, and sizes, kept of one file of a list.")

(define-record (listed (:constructor make-listed-file (&optional sums)) (:copier nil))
  "What a list, or a hash file, says of one file."
  (sums '() :documentation "Its sums, each (DIGEST SUM ...), the different ones by a digest in the list's order.")
  (sizes '() :documentation "Its different sizes in octets, in the list's order.")
  (more nil :documentation "True when the list gives more than *CONTRADICTIONS-MOST*, which are not kept.")
  (twice nil :documentation "True when a list Tuatara wrote names it twice."))

(define-record (sum-list (:constructor make-sum-list ()) (:copier nil))
  "A list of sums, as read."
  (files (make-hash-table :test 'equal)
         :documentation "What it says of each file, a LISTED, by the file's path from the directory.")
  (count 0 :documentation "How many lines of it give a sum.")
  (digests '() :documentation "The digests its sums are by.")
  (own nil :documentation "True when Tuatara wrote it.")
  (trouble '() :documentation "Why it is not whole, in words, a line for each reason."))

(defun add-sum (listed digest sum size)
  "Have LISTED take in one more line of its list: SUM by DIGEST and SIZE or NIL, beside
what other lines say. True when a line before gave the same sum."
  (flet ((with (new olds)
           (cond ((member new olds :test #'equal) olds)
                 ((< (length olds) *contradictions-most*) (append olds (list new)))
                 (t (setf (listed-more listed) t) olds))))
    (let ((kept (assoc digest (listed-sums listed))))
      (when size (setf (listed-sizes listed) (with size (listed-sizes listed))))
      (if kept
          (or (and (member sum (rest kept) :test #'string=) t)
              (progn (setf (rest kept) (with sum (rest kept))) nil))
          (progn (push (list digest sum) (listed-sums listed)) nil)))))

(defun contradictions (listed)
  "How the list contradicts itself about the file it says LISTED of, a line for each
way, with all the sums or sizes it gives; NIL when it does not."
  (flet ((all (what values)
           (format nil "the list gives ~r ~a of it: ~{~a~#[~; and ~:;, ~]~}" (length values) what values)))
    (append (loop for (digest . sums) in (listed-sums listed)
                  when (rest sums) collect (all (format nil "~a sums" (digest-name digest)) sums))
            (and (rest (listed-sizes listed))
                 (list (concatenate 'string (all "sizes" (mapcar (lambda (size) (format nil "~:d" size))
                                                                 (listed-sizes listed)))
                                    " octets")))
            (and (listed-more listed) (list "and more, not shown here"))
            (and (listed-twice listed) (list "the list names it twice, as no list Tuatara writes does")))))

(defun number-after (word line)
  "The whole number after WORD, with which LINE begins, or NIL."
  (and (uiop:string-prefix-p word line)
       (let ((end (position-if-not #'digit-char-p line :start (length word))))
         (whole-number line :start (length word) :end (or end (length line)) :most-digits 18 :digits-only t))))

(defun map-octet-lines (function octets path)
  "Call FUNCTION with each line of OCTETS, the content of the file at PATH: its number
from 1, the line without its newline, and true when one follows it. A line longer
than *LONGEST-LINE* is an error."
  (loop with length = (length octets)
        for number from 1
        for start = 0 then (1+ end)
        while (< start length)
        for end = (or (position 10 octets :start start) length)
        do (when (> (- end start) *longest-line*)
             (error 'file-system-error :operation "read" :path path
                                       :reason (format nil "a line of it is longer than ~:d octets" *longest-line*)))
           (funcall function number (octets-string octets :start start :end end :base t) (< end length))))

(defun read-sum-list (octets path directory stray)
  "The list whose content is OCTETS, the file at PATH, as a SUM-LIST, its files told by
their paths from DIRECTORY. STRAY is called with :OUT and the name of each file that
leads out of there (PATH-BELOW), :LONG and each name no file can have
\(*LONGEST-NAME*), and :ODD and each line that gives no sum, each with the number of
its line. A list is known as one Tuatara wrote by its first line
or its last, and is whole with both, the count in the last being that of its sums.
Refused when it takes more memory than there is room for. Called in the
background. Complexity: O(the list's size), in memory too."
  (let ((list (make-sum-list)) (room (heap-budget)) (size nil) (first t) (headed nil) (ended nil) (after nil)
        (twice '()))
    (map-octet-lines
     (lambda (number line whole)
       (job-check-stop)
       (when (shiftf first nil)
         (setf line (string-left-trim (list (code-char #xFEFF)) line)
               headed (uiop:string-prefix-p *list-heading* line)))
       (unless (blank-text-p line) (setf after ended))
       (cond ((blank-text-p line))
             ((char= (char line 0) #\#)
              (setf size (number-after "# size: " line))
              (when (and whole (search " files, " line)) (setf ended (or (number-after "# End: " line) ended))))
             (t (multiple-value-bind (digest sum name) (read-sum-line line)
                  (let ((relative (and name (path-below name directory))))
                    (when name
                      (incf (sum-list-count list))
                      (pushnew digest (sum-list-digests list)))
                    (cond ((null name) (funcall stray :odd line number))
                          ((null relative) (funcall stray :out name number))
                          ((> (string-octet-length relative) *longest-name*) (funcall stray :long name number))
                          (t (let ((listed (or (gethash relative (sum-list-files list))
                                               (setf (gethash relative (sum-list-files list)) (make-listed-file)))))
                               (when (add-sum listed digest sum size) (push listed twice)))
                             ;; its name, its sum and what holds them
                             (decf room (+ 320 (* (if (typep line 'base-string) 1 4) (length line))))))))
                (setf size nil)
                (when (minusp room) (refuse "~a is too long a list for the memory there is" path)))))
     octets path)
    (when (or headed ended)
      (setf (sum-list-own list) t)
      (dolist (listed twice) (setf (listed-twice listed) t))
      (setf (sum-list-trouble list)
            (append (unless headed
                      (list "THE LIST IS NOT AS WRITTEN: its first line is not there"))
                    (cond ((null ended)
                           (list "THE LIST IS CUT SHORT: its last line, with the count of its files, is not there"))
                          ((/= ended (sum-list-count list))
                           (list (format nil "THE LIST IS NOT AS WRITTEN: it ends by saying ~:d files, and has ~:d"
                                         ended (sum-list-count list))))
                          (after (list "THE LIST IS NOT AS WRITTEN: there is more after its last line"))))))
    list))
