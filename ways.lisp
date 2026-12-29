;;;; ways.lisp --- The directories of hash files below the one settled for a run.
;;;; Copyright (C) 2026 Michael A Jones.  GPL-3.0-or-later; see LICENSE.
;;;;
;;;; A HASH-TREE answers two questions while the evidence is walked through: what
;;;; a directory of hash files lists, and where the hash file of one file is. A
;;;; directory is taken only when it is the one the listing above it had, or else
;;;; the one seen first. Where the way to it is stopped, or it was not there, a
;;;; look says so for every file below.

(in-package #:evidence)

(define-record (hash-tree (:constructor %make-hash-tree (root tell)) (:copier nil))
  "The directory of hash files of a run, and what has been seen of those below it."
  (root nil :documentation "The directory, from the root, ending in /, or NIL where no hash files are looked for.")
  (tell nil :documentation "A function of MAKE-MET's arguments, called for a directory that cannot be gone through.")
  (ways (make-hash-table :test 'equal) :documentation "For a directory, as a path from ROOT: its stamp, or the look
that answers for all in it.")
  (listings (make-hash-table :test 'equal) :documentation "The listings made of them.")
  (seen (make-hash-table :test 'equal) :documentation "The stamps of those a listing above them had."))

(defun make-hash-tree (hashes tell)
  "The tree of the hash files the look HASHES was for, or of none when it is NIL; TELL
is called as MAKE-MET is for a directory that cannot be gone through."
  (let ((tree (%make-hash-tree (and hashes (slash-ended (look-path hashes))) tell)))
    (when hashes
      (setf (gethash "" (hash-tree-ways tree)) (if (look-found-p hashes) (look-stamp hashes) hashes)))
    tree))

(defun hash-tree-path (tree directories)
  "DIRECTORIES, a path in TREE, from the root."
  (concatenate 'string (hash-tree-root tree) directories))

(defun hash-tree-changed (tree directories)
  "That DIRECTORIES of TREE is not the one looked in, in words."
  (format nil "~a is no longer the directory looked in, or cannot be looked at" (hash-tree-path tree directories)))

(defun hash-tree-stop (tree directories why)
  "Note that TREE cannot be gone through at DIRECTORIES, and WHY: told once itself, and
the reason of all below it."
  (let ((path (hash-tree-path tree directories)))
    (funcall (hash-tree-tell tree) directories :shut :why why :hash (not-looked :directory path why))
    (setf (gethash directories (hash-tree-ways tree))
          (not-looked :directory path (format nil "~a: ~a" path why)))))

(defun hash-tree-way (tree directories)
  "The stamp of the directory of hash files for DIRECTORIES, a path in TREE, or the
look that answers for every file in it."
  (or (gethash directories (hash-tree-ways tree))
      (let* ((parent (and (string/= directories "") (directory-part (string-right-trim "/" directories))))
             (above (and parent (hash-tree-way tree parent))))
        (if (look-p above)
            above
            (hash-tree-first-way tree directories (and parent (gethash parent (hash-tree-listings tree))))))))

(defun hash-tree-first-way (tree directories above)
  "As HASH-TREE-WAY, for DIRECTORIES not asked for before; ABOVE is the listing of the
directory it is in, or NIL."
  (let* ((path (hash-tree-path tree directories))
         (now (look path :of :directory))
         (stamp (look-stamp now))
         (listed (gethash directories (hash-tree-seen tree)))
         (then (if (eq listed :unexamined) stamp listed)))
    (cond ((look-why now) (hash-tree-stop tree directories (look-why now)))
          ((and then (not (same-directory-p path then)))
           (hash-tree-stop tree directories (hash-tree-changed tree directories)))
          ((null stamp) now)
          ((not (eq :directory (stamp-kind stamp)))
           (hash-tree-stop tree directories (not-a-file-words (stamp-kind stamp))))
          ;; put there since the listing above it, which had none
          ((and above (not then))
           (let ((name (unslashed directories)))
             (look-in above (subseq name (length (directory-part name))) :of :directory)))
          (t (setf (gethash directories (hash-tree-ways tree)) (or then stamp))))))

(defun hash-tree-list (tree directories)
  "The listing of the hash files of DIRECTORIES, a path in TREE; the look that answers
for every file there; or NIL where no hash files are looked for."
  (let ((way (and (hash-tree-root tree) (hash-tree-way tree directories))))
    (cond ((null way) nil)
          ((look-p way) way)
          (t (multiple-value-bind (listing why) (list-directory (hash-tree-path tree directories) way)
               (if why
                   (hash-tree-stop tree directories why)
                   (loop for name being the hash-keys of (listing-entries listing) using (hash-value entry)
                         when (eq :directory (second entry))
                           do (setf (gethash (concatenate 'string directories name "/") (hash-tree-seen tree))
                                    (or (fifth entry) :unexamined))
                         finally (return (setf (gethash directories (hash-tree-listings tree)) listing)))))))))

(defun hash-tree-stood (tree directories looked)
  "LOOKED, which found no hash file for a file in DIRECTORIES, a path in TREE; or that
it was not looked for after all, when a directory on the way there is no longer
the one seen."
  (dolist (on (cons "" (loop for at = (position #\/ directories) then (position #\/ directories :start (1+ at))
                             while at collect (subseq directories 0 (1+ at))))
              looked)
    (let ((way (gethash on (hash-tree-ways tree))))
      (cond ((null way) (return looked))
            ((look-p way)
             (return (if (eq :not-found (look-answer way))
                         way
                         (not-looked :hash-file (look-path looked) (look-why way)))))
            ((not (same-directory-p (hash-tree-path tree on) way))
             (return (not-looked :hash-file (look-path looked) (hash-tree-changed tree on))))))))

(defun hash-tree-look (tree relative)
  "The look for the hash file in TREE of the file RELATIVE, or NIL where none are
looked for. Complexity: of RELATIVE and the directories on the way to it alone."
  (and (hash-tree-root tree)
       (let* ((directories (directory-part relative)) (way (hash-tree-way tree directories))
              (path (hash-file-path (hash-tree-root tree) relative)))
         (cond ((not (look-p way))
                (let ((now (look path :of :hash-file)))
                  (if (eq :not-found (look-answer now)) (hash-tree-stood tree directories now) now)))
               ((eq :not-found (look-answer way)) (hash-tree-stood tree directories way))
               (t (not-looked :hash-file path (look-why way)))))))
