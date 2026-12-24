;;; config-tests.el --- Offline regression tests -*- lexical-binding: t; -*-

;; Run from the repository root:
;; emacs -Q --batch -l test/config-tests.el -f ert-run-tests-batch-and-exit

(require 'ert)
(require 'cl-lib)

(when noninteractive
  (setq user-emacs-directory
        (file-name-directory (directory-file-name (file-name-directory load-file-name)))
        user-init-file (locate-user-emacs-file "init.el"))
  (load (locate-user-emacs-file "early-init.el") nil t)
  (load user-init-file nil t)
  (save-place-mode -1))

(defconst tau-test--loaded-at-startup
  (seq-filter #'featurep '(org chinese-tiger tau-dict tau-math-aas)))

(ert-deftest tau-startup ()
  (should-not tau-test--loaded-at-startup)
  (should (memq 'tau-gruvbox custom-enabled-themes))
  (should (eq (key-binding (kbd "C-c y")) 'tau-dict-lookup))
  (should (eq (key-binding (kbd "C-c f r")) 'recentf-open))
  (should (eq (key-binding (kbd "C-c t l")) 'display-line-numbers-mode))
  (should (eq (key-binding (kbd "C-c c")) 'org-capture))
  (should (eq (key-binding (kbd "C-c s")) 'project-find-regexp)))

(ert-deftest tau-programming-mode ()
  (with-temp-buffer
    (emacs-lisp-mode)
    (should display-line-numbers-mode)
    (should hs-minor-mode)
    (should electric-pair-mode))
  (when (treesit-available-p)
    (should (eq (alist-get 'python-mode major-mode-remap-alist) 'python-ts-mode))))

(defun tau-test--type (text)
  "Insert TEXT through the normal post-self-insert hooks."
  (dolist (last-command-event (string-to-list text))
    (self-insert-command 1)))

(ert-deftest tau-org-ordinary-typing ()
  (with-temp-buffer
    (org-mode)
    (should (eq (key-binding (kbd "TAB")) 'org-cycle))
    (cl-letf (((symbol-function 'org-element-context)
               (lambda (&rest _) (ert-fail "Unexpected context parse"))))
      (tau-test--type "a nice day"))))

(ert-deftest tau-org-math-input ()
  (with-temp-buffer
    (org-mode)
    (insert "中文")
    (tau-test--type "mkff")
    (should (equal (buffer-string) "中文\\(\\frac{}{}\\)"))
    (tau-test--type ";a")
    (should (tau-math-aas-tab))
    (tau-test--type "xsr")
    (should (equal (buffer-string) "中文\\(\\frac{\\alpha}{x^{2}}\\)"))))

(ert-deftest tau-org-formula-boundaries ()
  (require 'chinese-tiger)
  (with-temp-buffer
    (org-mode)
    (insert "\\(x\\) then \\(y{}\\)")
    (goto-char 4)
    (should (tau-math-aas-tab))
    (should (equal (point) 6))
    (should-not (tau-math-aas--in-math-p))
    (erase-buffer)
    (tau-test--type "dm")
    (should (chinese-tiger--auto-english-p))
    (should (tau-math-aas-tab))
    (should (eobp))
    (should-not (chinese-tiger--auto-english-p))))

(ert-deftest tau-org-protected-text ()
  (dolist (pair '(("#+begin_src text\n" "\n#+end_src\n")
                  ("* " "") ("| " " |") ("~x " "~") ("[[url][x " "]]")))
    (with-temp-buffer
      (org-mode)
      (insert (car pair) (cadr pair))
      (goto-char (1+ (length (car pair))))
      (tau-test--type "mk")
      (should (equal (buffer-string) (concat (car pair) "mk" (cadr pair)))))))

(ert-deftest tau-latex-built-in-tab ()
  (with-temp-buffer
    (latex-mode)
    (let ((normal (key-binding (kbd "TAB"))))
      (tau-test--type "mkff")
      (should (equal (buffer-string) "\\(\\frac{}{}\\)"))
      (should (eq (key-binding (kbd "TAB")) 'tau-math-aas-tab))
      (tau-math-aas-mode -1)
      (should (eq (key-binding (kbd "TAB")) normal)))))

(ert-deftest tau-org-display-math-centering ()
  (with-temp-buffer
    (org-mode)
    (insert "\\[x\\]")
    (let ((ov (make-overlay (point-min) (point-max))))
      (overlay-put ov 'org-overlay-type 'org-latex-overlay)
      (overlay-put ov 'display '(image :type svg))
      (org-latex-preview-center-mode 1)
      (should (overlay-get ov 'before-string))
      (overlay-put ov 'before-string "diagnostic")
      (org-latex-preview-center-mode -1)
      (should (equal (overlay-get ov 'before-string) "diagnostic")))))

(ert-deftest tau-org-preview-without-tex ()
  (with-temp-buffer
    (org-mode)
    (cl-letf (((symbol-function 'display-images-p) (lambda (&rest _) t))
              ((symbol-function 'executable-find) (lambda (&rest _) nil)))
      (tau--org-enable-preview)
      (insert "\\[x\\]\n")
      (should-not (bound-and-true-p org-latex-preview-mode))
      (should-not org-latex-preview-center-mode))))

(ert-deftest tau-org-fontification ()
  (with-temp-buffer
    (org-mode)
    (insert "* 标题\n正文 \\(\\alpha+2\\)\n")
    (font-lock-ensure)
    (should (get-text-property 1 'composition))
    (goto-char (point-min))
    (search-forward "alpha")
    (should (memq 'tau-org-latex-symbol-face
                  (get-text-property (1- (point)) 'face)))
    (tau-org-pretty-mode -1)
    (should-not (get-text-property 1 'composition))))

(ert-deftest tau-org-layout-toggle ()
  (with-temp-buffer
    (org-mode)
    (tau-org-pretty-mode -1)
    (setq-local line-spacing 1)
    (tau-org-pretty-mode 1)
    (tau-org-pretty-mode 1)
    (should (memq #'tau-org-pretty--update-window-margins
                  window-size-change-functions))
    (should-not (memq #'tau-org-pretty--update-window-margins
                      (default-value 'window-size-change-functions)))
    (tau-org-pretty-mode -1)
    (should (eq line-spacing 1))
    (should-not (memq #'tau-org-pretty--update-window-margins
                      window-size-change-functions))))

(ert-deftest tau-tiger-typing ()
  (with-temp-buffer
    (activate-input-method "chinese-tiger")
    (unwind-protect
        (progn
          (should (eq input-method-function 'chinese-tiger-input-method))
          (let ((unread-command-events (list ?\s)))
            (should (equal (funcall input-method-function ?a) '(?来))))
          (should (equal (funcall input-method-function ?,) '(?，)))
          (insert "3")
          (should (equal (funcall input-method-function ?.) '(?.))))
      (deactivate-input-method))
    (should-not (memq #'chinese-tiger--update-indicator post-command-hook))))

(ert-deftest tau-tiger-org-context ()
  (require 'chinese-tiger)
  (with-temp-buffer
    (org-mode)
    (insert "\\(1\\) ")
    (goto-char 4)
    (should (chinese-tiger--auto-english-p))
    (let ((cached (chinese-tiger--org-context)))
      (should (eq cached (chinese-tiger--org-context)))
      (insert "2")
      (should-not (eq cached (chinese-tiger--org-context))))
    (forward-char 2)
    (should-not (chinese-tiger--auto-english-p))))

(ert-deftest tau-dict-lookup-and-lemma ()
  (skip-unless (sqlite-available-p))
  (require 'tau-dict)
  (unwind-protect
      (progn
        (should-not (tau-dict--query "，。"))
        (let ((result (tau-dict--query "“Went”")))
          (should (equal (car (plist-get result :entry)) "went"))
          (should (equal (car (plist-get result :lemma-entry)) "go")))
        (with-temp-buffer
          (insert "中文user’s")
          (should (equal (tau-dict--target-word) "user’s"))))
    (tau-dict--close-db)))

(ert-deftest tau-flyspell-idle-cache ()
  (with-temp-buffer
    (insert "wrld")
    (should-not (tau--flyspell-cache-suggestions 1 5 '("wrld" 1 ("world") nil)))
    (cl-letf (((symbol-function 'ispell--run-on-word)
               (lambda (_) (ert-fail "Unexpected synchronous lookup"))))
      (should (equal (tau--flyspell-suggestions "wrld" t) '("world")))
      (should-not (tau--flyspell-suggestions "other" t))
      (with-temp-buffer
        (should-not (tau--flyspell-suggestions "wrld" t))))))

;;; config-tests.el ends here
