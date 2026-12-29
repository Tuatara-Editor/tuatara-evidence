;;;; looks.lisp --- Looks at the disk, each a record of what was asked, what was found, and when.
;;;; Copyright (C) 2026 Michael A Jones.  GPL-3.0-or-later; see LICENSE.
;;;;
;;;; A report says what was found, or not found, only from such a record, and only
;;;; the functions here make one. "Not found" comes from the disk alone: from LOOK,
;;;; or from a listing LIST-DIRECTORY made. Where the disk was not asked, NOT-LOOKED
;;;; says why. Every path is whole, from the root.

(in-package #:evidence)

(define-record (look (:constructor %make-look (of path answer stamp why time)) (:copier nil))
  "What came of one path looked for."
  (of :file :documentation "What was looked for: :FILE, :HASH-FILE or :DIRECTORY.")
  (path "" :documentation "The path, from the root.")
  (answer :found :documentation ":FOUND, :NOT-FOUND, :FAILED when it could not be looked at, or :NOT-LOOKED.")
  (stamp nil :documentation "The stamp of what was found, or NIL.")
  (why nil :documentation "Why it could not be looked at, or was not looked for, in words, or NIL.")
  (time 0 :documentation "When, a universal time."))

(define-record (listing (:constructor %make-listing (path entries time)) (:copier nil))
  "What one listing of a directory gave."
  (path "" :documentation "The directory, from the root, ending in /.")
  (entries nil :documentation "A table from each name to its entry, as DIRECTORY-ENTRIES gives it.")
  (time 0 :documentation "When it was made, a universal time."))

(defun look-record (of path answer &optional stamp why (time (get-universal-time)))
  "A record, its PATH refused unless it is from the root: a part of one would be
looked for in whatever directory Tuatara was started in."
  (unless (uiop:string-prefix-p "/" path) (error "Not a path from the root: ~s" path))
  (%make-look of path answer stamp why time))

(defun look (path &key (follow nil) (of :file))
  "Ask the disk what is at PATH, a link there followed only with FOLLOW."
  (look-record of path :not-looked)
  (handler-case (path-stamp path :follow follow)
    (file-system-error (condition) (look-record of path :failed nil (failure-words condition :said t)))
    (:no-error (stamp &rest more)
      (declare (ignore more))
      (look-record of path (if stamp :found :not-found) stamp))))

(defun not-looked (of path why)
  "That PATH was not looked for, and WHY."
  (look-record of path :not-looked nil why))

(defun unslashed (directory)
  "DIRECTORY without the / at its end, but / itself."
  (if (string= directory "/") directory (string-right-trim "/" directory)))

(defun look-at-directory (directory)
  "LOOK for the directory DIRECTORY, by whatever name, a link too."
  (look (unslashed directory) :follow t :of :directory))

(defun link-on-way-p (path)
  "True when a directory of PATH is reached by a link."
  (loop for directory = (directory-part path) then (directory-part (unslashed directory))
        until (string= directory "/")
        ;; NIL where not even its parent can be resolved: higher up then
        do (let ((real (real-path-or-parent (unslashed directory))))
             (when real (return (string/= (slash-ended real) directory))))))

(defun look-file (path &key (of :file))
  "LOOK at PATH following no link: with one on the way it is not looked for."
  (if (link-on-way-p path)
      (not-looked of path "a link is on the way, which is not followed")
      (look path :of of)))

(defun not-a-file-words (kind)
  "What something of KIND, as DIRECTORY-ENTRIES says it, is, that is no file, in words."
  (case kind
    (:symlink "a link, which is not followed")
    (:directory "a directory")
    (:regular "a file, and no directory")
    (t "neither a file nor a directory")))

(defun list-directory (directory stamp)
  "The listing of DIRECTORY, ending in /, which is the one STAMP was taken of; NIL and
why it cannot be listed, in words."
  (multiple-value-bind (entries why) (directory-entries directory :stamps t :links nil :same-as stamp)
    (if why
        (values nil why)
        (let ((table (make-hash-table :test 'equal :size (max 7 (length entries)))))
          (dolist (entry entries)
            (setf (gethash (first entry) table) entry))
          (%make-listing directory table (get-universal-time))))))

(defun look-in (listing name &key (of :file))
  "What LISTING says of NAME in its directory."
  (let ((entry (gethash name (listing-entries listing))))
    (look-record of (concatenate 'string (listing-path listing) name) (if entry :found :not-found)
                 (fifth entry) nil (listing-time listing))))

(defun look-found-p (look)
  "True when something was found."
  (eq :found (look-answer look)))

(defun look-fields (look)
  "What a scratch list keeps of LOOK, or of none."
  (if look
      (list (look-of look) (look-path look) (look-answer look) (look-stamp look) (look-why look) (look-time look))
      (list nil nil nil nil nil nil)))

(defun fields-look (of path answer stamp why time)
  "The look whose LOOK-FIELDS these are, or NIL."
  (and of (look-record of path answer stamp why time)))

(defun same-directory-p (directory stamp)
  "True when DIRECTORY, by whatever name, is still the one STAMP was taken of; NIL
when it is another, is gone, or cannot be looked at."
  (let ((real (real-path-or-parent (unslashed directory))))
    (and real (stamp-stands-p real stamp) t)))
