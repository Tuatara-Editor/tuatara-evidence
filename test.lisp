;;;; test.lisp --- The evidence package: files asked about, shown in the mode line, and copied out.
;;;; Copyright (C) 2026 Michael A Jones.  GPL-3.0-or-later; see LICENSE.

(in-package #:tuatara.tests)

(define-test evidence
  :description "The evidence package: describe-evidence, the mode line, and files copied out with a log.")

(define-test (evidence described)
  (with-invented-places (place '() "cases/1/evidence/a" "cases/1/notes" "work/")
    (sb-posix:link (place "cases/1/evidence/a") (place "work/second"))
    (setf tuatara-user:*evidence-directories* (list (place "cases/**/evidence/")))
    (loop for (name . words) in '(("cases/1/evidence/a" "Yes: " "evidence directory") ("cases/1/notes" "No: ")
                                  ("work/second" "Not said to be evidence" "another name in the evidence directory"))
          do (let ((f (run-keys (format nil "C-x C-f C-a C-k ~a RET M-x d e s c r i b e - e v i d e n c e RET"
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
               (run-keys (list (format nil "C-x C-f C-a C-k ~a RET M-x c o p y - f r o m - e v i d e n c e RET ~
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
