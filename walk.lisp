;;;; walk.lisp --- Going through evidence and its hash files, side by side.
;;;; Copyright (C) 2026 Michael A Jones.  GPL-3.0-or-later; see LICENSE.
;;;;
;;;; MAP-MET calls a function with a MET for each file of the evidence, and each
;;;; hash file whose file is gone. The hash files are reached through the
;;;; HASH-TREE of ways.lisp.

(in-package #:evidence)

;;; What is met

(define-record (met (:constructor make-met (path kind &key stamp why hash)) (:copier nil))
  "Something met in a directory, with its hash file, or a hash file without it, and
what is gathered of it before its lines are written."
  (path "" :documentation "Its path from the directory; that of a directory ends in /.")
  (kind :file :documentation "What it is: :FILE, :LINK, :OTHER (a pipe, a socket, a device), :UNREAD (it cannot be
told what is there), :GONE, :EMPTY (a directory chosen, with nothing in it), or among the hash files, its path then
from there, :STRAY, none of them, or :SHUT, a directory of them that cannot be read.")
  (stamp nil :documentation "The stamp of a file as it was met.")
  (why nil :documentation "What else is known of it, in words, or NIL.")
  (hash nil :documentation "The look for its hash file, or for the directory that would hold it; for a :STRAY or
:SHUT, for itself; NIL where no hash files are looked for.")
  (name nil :documentation "The path its hash file says the sum is of.")
  (sum nil :documentation "The sum its hash file says, or NIL.")
  (trouble nil :documentation "Why its hash file gives no sum, in words.")
  (unread nil :documentation "True when its hash file could not be read.")
  (made '() :documentation "The sums made of it, each (SUM . MADE), MADE as a report takes it.")
  (octets nil :documentation "How many octets were summed last.")
  (failure nil :documentation "Why it was not summed, or no hash file was written, in words.")
  (written nil :documentation "True once a hash file was written for it."))

(defun met-held (met)
  "What MET's hash file is: NIL for none; :FILE; :BAD when what is there is no use, as
a link; :TAKEN when a directory has its place, which no hash file ever is;
:UNKNOWN when it cannot be told whether there is one."
  (let ((look (met-hash met)))
    (cond ((null look) nil)
          ((look-found-p look)
           (case (and (look-stamp look) (stamp-kind (look-stamp look)))
             (:regular :file)
             (:directory :taken)
             (t :bad)))
          ((eq :not-found (look-answer look)) nil)
          (t :unknown))))

(defun hash-trouble (met)
  "What is in the place of MET's hash file when it is :BAD or :TAKEN, in words."
  (let ((stamp (look-stamp (met-hash met))))
    (if stamp (not-a-file-words (stamp-kind stamp)) "it could not be examined")))

(defun by-name (path)
  "What a file at PATH is that no listing of its directory had, asked for by its name:
its kind (MET) and why, in words."
  (let ((now (look-file path)))
    (cond ((eq :not-found (look-answer now)) (values :gone "not found when looked for"))
          ((not (look-found-p now)) (values :unread (look-why now)))
          (t (case (and (look-stamp now) (stamp-kind (look-stamp now)))
               (:regular (values :unread "it was found, and was not in the listing of its directory"))
               (:directory (values :gone "a directory was found there"))
               (:symlink (values :gone "a link was found there, which is not followed"))
               (t (values :gone "what was found there is neither a file nor a directory")))))))

(defun map-met (function top hashes relatives cancel &optional (drive #'identity))
  "Call FUNCTION with a MET for each thing in the directory TOP at RELATIVES, paths
from there, none in another, and below those that are a directory's, ending in /,
or \"\" for all; and for each hash file whose file is gone in the directory the
look HASHES was for, or NIL to look for none. Both are listed a directory at a
time, in step, so that each thing and each hash file is met once and no more
names are held than those of the directories on the way. A hash file whose file
is gone is met whatever has taken the name of either. No link is followed, and a
directory that is not the one met before is not gone through. No access time
changes where the system allows. DRIVE is called with the path of each directory
another drive is mounted on. A job asked to stop, or CANCEL's car true, ends it.
Returns a function of a relative path that gives the look for its hash file.
Complexity: O(n log n) in what the directories hold; of a single file only it
and its hash file are looked at."
  (let* ((tree (make-hash-tree hashes (lambda (path kind &rest more)
                                        (funcall function (apply #'make-met path kind more)))))
         (walk (make-walk function top tree drive cancel)))
    (dolist (relative relatives)
      (job-check-stop)
      (walk-asked walk relative))
    (lambda (relative) (hash-tree-look tree relative))))

;;; The walk

(define-record (walk (:constructor make-walk (function top tree drive cancel)) (:copier nil))
  "A walk through evidence, as MAP-MET makes it."
  (function nil :documentation "Called with each MET.")
  (top "" :documentation "The evidence directory, from the root, ending in /.")
  (tree nil :documentation "The HASH-TREE of its hash files.")
  (drive nil :documentation "Called with each directory another drive is mounted on.")
  (cancel nil :documentation "A list whose car is true once the walk is to end."))

(defun walk-tell (walk path kind &rest more)
  "Hand the MET of PATH, KIND and MORE, as MAKE-MET takes them, to the caller of WALK."
  (funcall (walk-function walk) (apply #'make-met path kind more)))

(defun walk-full (walk relative)
  "RELATIVE, a path in the evidence of WALK, from the root."
  (concatenate 'string (walk-top walk) relative))

(defun walk-entry (walk path stamp hash)
  "Tell what a listing had at PATH, with STAMP and the look HASH for its hash file."
  (cond ((null stamp) (walk-tell walk path :unread :why "it could not be examined" :hash hash))
        ((eq :regular (stamp-kind stamp)) (walk-tell walk path :file :stamp stamp :hash hash))
        (t (walk-tell walk path (if (eq :symlink (stamp-kind stamp)) :link :other) :hash hash))))

(defun walk-pair (walk directories entries gone)
  "Tell what is in one directory of the evidence, ENTRIES, with its hash files; GONE,
\(KIND . WHY), is what the hash files without a file there are told as."
  (let* ((tree (walk-tree walk))
         (found (hash-tree-list tree directories))
         (left (make-hash-table :test 'equal)) (below (make-hash-table :test 'equal)))
    (when (listing-p found)
      (maphash (lambda (name entry) (setf (gethash name left) entry)) (listing-entries found)))
    (loop for (name kind nil nil stamp) in entries
          do (setf (gethash name below) kind)
             (unless (eq kind :directory)
               (let* ((relative (concatenate 'string directories name)) (hash-name (hash-file-name name))
                      (entry (gethash hash-name left)))
                 (when (and entry (not (eq :directory (second entry)))) (remhash hash-name left))
                 (walk-entry walk relative stamp
                             (cond ((not (listing-p found)) (hash-tree-look tree relative))
                                   (entry (look-in found hash-name :of :hash-file))
                                   (t (hash-tree-stood tree directories
                                                       (look-in found hash-name :of :hash-file))))))))
    (dolist (name (sort (loop for name being the hash-keys of left collect name) #'string<))
      (walk-left walk found directories name below gone))))

(defun walk-left (walk hashed directories name below gone)
  "Tell what NAME in the listing HASHED of hash files is, which none of the files of
DIRECTORIES has; BELOW is a table of the kinds of what is in that directory, and
GONE as WALK-PAIR takes it."
  (let* ((path (concatenate 'string directories name)) (stem (hash-file-stem name))
         (entry (gethash name (listing-entries hashed))) (kind (second entry)) (there (gethash name below)))
    ;; what a directory there has the name of is met with it, but a hash file is that of its own file too
    (cond ((and (eq there :directory) (not (and stem (eq kind :regular)))))
          ((eq kind :directory)
           (walk-pair walk (concatenate 'string path "/") '()
                      (case there
                        ((nil) gone)
                        (:symlink (cons :unread "a link is on the way, which is not followed"))
                        (t (cons :gone (format nil "at ~a was found ~a" path (not-a-file-words there)))))))
          (stem (walk-gone-file walk (concatenate 'string directories stem) (look-in hashed name :of :hash-file)
                                (eq :directory (gethash stem below)) gone))
          ;; it may have been a directory of them, or be one
          ((or (eq kind :symlink) (null (fifth entry)))
           (hash-tree-stop (walk-tree walk) (concatenate 'string path "/")
                           (if (fifth entry) (not-a-file-words kind) "it could not be examined")))
          (t (walk-tell walk path :stray :hash (look-in hashed name :of :hash-file)
                                         :why (if (eq kind :regular)
                                                  "its name is no hash file's"
                                                  (not-a-file-words kind)))))))

(defun walk-gone-file (walk relative seen directory-there gone)
  "Tell of the file RELATIVE, that the hash file the look SEEN found is for and no
listing had: asked for by name before it is told as gone, as it may have come
since. DIRECTORY-THERE is true when a directory has its name."
  (cond (directory-there (walk-tell walk relative :gone :why "a directory was found there" :hash seen))
        ((eq :gone (car gone))
         (multiple-value-bind (kind why) (by-name (walk-full walk relative))
           ;; what stands on the way says more than that nothing is there
           (walk-tell walk relative kind :why (if (eq kind :gone) (or (cdr gone) why) why) :hash seen)))
        (t (walk-tell walk relative (car gone) :why (cdr gone) :hash seen))))

(defun walk-unread (walk directories why)
  "Tell that DIRECTORIES of the evidence could not be gone through, and WHY, then the
hash files there."
  (walk-tell walk directories :unread :why why)
  (walk-pair walk directories '()
             (cons :unread (format nil "~a was not read: ~a"
                                   (if (string= directories "") "the directory" directories)
                                   why))))

(defun walk-unread-file (walk relative why)
  "Tell that the file RELATIVE could not be looked at, and WHY, with its hash file."
  (walk-tell walk relative :unread :why why :hash (hash-tree-look (walk-tree walk) relative)))

(defun walk-one-file (walk relative)
  "Tell what is at RELATIVE, a file asked for by name."
  (let ((now (look (walk-full walk relative)))
        (hash (hash-tree-look (walk-tree walk) relative)))
    (case (look-answer now)
      (:found (walk-entry walk relative (look-stamp now) hash))
      (:not-found (walk-tell walk relative :gone :hash hash))
      (t (walk-tell walk relative :unread :why (look-why now) :hash hash)))))

(defun walk-file-before (walk relative)
  "Where a directory was asked for by name at RELATIVE: a file whose hash file has
that name is gone."
  (let ((hash (and (string/= relative "") (hash-tree-look (walk-tree walk) relative))))
    (when (and hash (look-found-p hash) (eq :regular (stamp-kind (look-stamp hash))))
      (walk-tell walk relative :gone :why "a directory was found there" :hash hash))))

(defun walk-gone-directory (walk relative)
  "Tell of the directory RELATIVE, ending in /, that is not there, and what its
directory among the hash files still has."
  (let* ((name (string-right-trim "/" relative))
         (hash (and (string/= name "") (hash-tree-look (walk-tree walk) name))))
    (if (and hash (not (eq :not-found (look-answer hash))))
        (walk-tell walk name :gone :hash hash)
        (walk-tell walk (if (string= name "") "./" relative) :gone :why "not found when looked for")))
  (walk-pair walk relative '() (list :gone)))

(defun walk-hash-directory-p (walk relative)
  "True when what was at RELATIVE has a directory among the hash files."
  (let ((tree (walk-tree walk)))
    (and (hash-tree-root tree)
         (not (look-p (hash-tree-way tree (directory-part relative))))
         (let ((stamp (look-stamp (look (hash-tree-path tree relative) :of :directory))))
           (and stamp (eq :directory (stamp-kind stamp)))))))

(defun walk-listed (walk directory expected)
  "Tell what is in DIRECTORY of the evidence, from the root, which is to be the one the
stamp EXPECTED was taken of. Returns the entries of the directories in it that
are to be gone through."
  (let ((directories (subseq directory (length (walk-top walk)))))
    (multiple-value-bind (entries why) (directory-entries directory :stamps t :links nil :same-as expected)
      (when why
        (walk-unread walk directories why)
        (return-from walk-listed '()))
      (walk-pair walk directories entries (list :gone))
      (loop for entry in entries for (name kind nil nil stamp) = entry
            for path = (concatenate 'string directories name "/")
            when (eq kind :directory)
              if stamp
                collect entry
                and do (unless (= (stamp-dev expected) (stamp-dev stamp)) (funcall (walk-drive walk) path))
              else do (walk-unread walk path "it could not be examined")))))

(defun walk-whole (walk relative stamp)
  "Go through the directory RELATIVE, ending in /, met with STAMP, and all below it."
  (let ((entering nil) (expected stamp))
    (flet ((told-not-entered ()
             (when entering
               (walk-unread walk (car (shiftf entering nil)) "the system makes up what is in it (as in /proc)"))))
      (unless (walk-directory (walk-full walk relative)
                              (lambda (directory below entry)
                                (declare (ignore directory))
                                (if (null entry)
                                    (when entering (setf expected (cdr (shiftf entering nil))))
                                    (progn (told-not-entered)
                                           (setf entering (cons (concatenate 'string relative below (first entry) "/")
                                                                (fifth entry))))))
                              :list (lambda (directory) (walk-listed walk directory expected))
                              :no-pseudo t :cancel (walk-cancel walk))
        (job-check-stop))
      (told-not-entered))))

(defun walk-asked-directory (walk relative way)
  "Tell what is at and below RELATIVE, a directory's path asked for, WAY from the root."
  (let* ((now (look way :of :directory)) (stamp (look-stamp now)))
    (cond ((look-why now) (walk-unread walk relative (look-why now)))
          ((null stamp) (walk-gone-directory walk relative))
          ((eq :directory (stamp-kind stamp))
           (walk-file-before walk (string-right-trim "/" relative))
           (walk-whole walk relative stamp))
          (t (walk-unread walk relative "what was found there is no directory")))))

(defun walk-asked (walk relative)
  "Tell what is at RELATIVE, one of the paths asked for, a directory's ending in /, and
below it."
  (let* ((directory-p (or (string= relative "") (uiop:string-suffix-p relative "/")))
         (way (walk-full walk (if directory-p relative (directory-part relative))))
         (real (real-path-or-parent (string-right-trim "/" way))))
    (cond ((and real (string/= (slash-ended real) way))
           (let ((why "it was reached by a link when looked at, which is not followed"))
             (if directory-p (walk-unread walk relative why) (walk-unread-file walk relative why))))
          (directory-p (walk-asked-directory walk relative way))
          (t (handler-case
                 (if (and (eq :not-found (look-answer (look (walk-full walk relative))))
                          (walk-hash-directory-p walk relative))
                     (walk-gone-directory walk (concatenate 'string relative "/"))
                     (walk-one-file walk relative))
               (file-system-error (condition)
                 (walk-unread-file walk relative (failure-words condition :said t))))))))
