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

(ert-deftest tau-math-insertion-keys ()
  (dolist (mode '(org-mode latex-mode))
    (with-temp-buffer
      (funcall mode)
      (tau-test--type "mk dm")
      (should (equal (buffer-string) "mk dm"))
      (should (eq (key-binding (kbd "C-c m")) 'tau-math-aas-insert-inline))
      (should (eq (key-binding (kbd "C-c n")) 'tau-math-aas-insert-display))
      (should (eq (key-binding (kbd "C-c d")) 'duplicate-dwim))
      (tau-math-aas-mode -1)
      (should-not (eq (key-binding (kbd "C-c n")) 'tau-math-aas-insert-display))
      (should-not (eq (key-binding (kbd "C-c m")) 'tau-math-aas-insert-inline)))))

(ert-deftest tau-tiger-org-math-keys ()
  (pcase-dolist (`(,key ,expected) '(("C-c m" "中文\\(x\\)")
                                     ("C-c n" "中文\\[\nx\n\\]")))
    (with-temp-buffer
      (org-mode)
      (activate-input-method "chinese-tiger")
      (unwind-protect
          (progn
            (insert "中文")
            (should-not (chinese-tiger--auto-english-p))
            (call-interactively (key-binding (kbd key)))
            (should (equal current-input-method "chinese-tiger"))
            (should (chinese-tiger--auto-english-p))
            (should-error (tau-math-aas-insert-inline) :type 'user-error)
            (apply #'insert (funcall input-method-function ?x))
            (should (equal (buffer-string) expected))
            (should (tau-math-aas-tab))
            (should (eobp))
            (should-not (chinese-tiger--auto-english-p)))
        (deactivate-input-method)))))

(ert-deftest tau-org-math-input ()
  (with-temp-buffer
    (org-mode)
    (insert "中文")
    (tau-math-aas-insert-inline)
    (tau-test--type "ff")
    (should (equal (buffer-string) "中文\\(\\frac{}{}\\)"))
    (tau-test--type ";a")
    (should (tau-math-aas-tab))
    (tau-test--type "xsr")
    (should (equal (buffer-string) "中文\\(\\frac{\\alpha}{x^{2}}\\)"))))

(ert-deftest tau-tex-snippets-by-keystroke ()
  (dolist (mode '(org-mode latex-mode))
    (pcase-dolist
        (`(,keys ,expected)
         '(("eps" "\\epsilon") ("vhi" "\\varphi") ("Sig" "\\Sigma")
           ("xinn" "x\\in") ("xinv" "x^{-1}") ("x--" "x^-")
           ("--" "\\longleftrightarrow") ("<==" "&\\leq")
           ("c.." "\\cdots") ("pii" "p_i") ("psi~" "\\tilde{\\psi}")
           ("bbr" "\\mathbb{R}") ("FF" "\\mathscr{F}") ("asin" "\\arcsin")
           ("hbar" "\\hbar") ("bcap" "\\bigcap_{}^{}") ("sec" "\\sec")
           ("par" "\\partial") ("tbf" "\\textbf{}")
           ("sq" "\\sqrt{}") ("bra" "\\bra{}")
           ("bm" "\\bm{}") ("bmod" "\\bmod{}")
           ("bmat" "\\begin{bmatrix}\n  \n\\end{bmatrix}")
           ("ii" "\\int") ("iint" "\\iint_{-\\infty}^{\\infty} {} \\, d{}")
           ("prod" "\\prod_{}^{n} ") ("notin" "\\notin")
           ("\\arccos" "\\arccos") ("\\operatorname{dim}" "\\operatorname{dim}")
           ("\\begin{bmatrix}" "\\begin{bmatrix}")))
      (with-temp-buffer
        (funcall mode)
        (tau-math-aas-insert-inline)
        (tau-test--type keys)
        (should (equal (buffer-string) (concat "\\(" expected "\\)")))))))

(ert-deftest tau-tex-snippet-fields ()
  (dolist (mode '(org-mode latex-mode))
    (with-temp-buffer
      (funcall mode)
      (tau-math-aas-insert-inline)
      (tau-test--type "//bbr")
      (should (tau-math-aas-tab))
      (tau-test--type "xsr")
      (should (equal (buffer-string) "\\(\\frac{\\mathbb{R}}{x^{2}}\\)")))
    (with-temp-buffer
      (funcall mode)
      (tau-math-aas-insert-inline)
      (tau-test--type "bmat")
      (should (looking-at-p (rx "\n\\end{bmatrix}")))
      (tau-test--type "x")
      (should (equal (buffer-string) "\\(\\begin{bmatrix}\n  x\n\\end{bmatrix}\\)")))
    (with-temp-buffer
      (funcall mode)
      ;; Continuing the short form after moving point must not replace it.
      (tau-math-aas-insert-inline)
      (tau-test--type "bm")
      (forward-char 1)
      (tau-test--type "at")
      (should (equal (buffer-string) "\\(\\bm{}at\\)")))))

(ert-deftest tau-tex-snippet-scopes ()
  (dolist (mode '(org-mode latex-mode))
    (pcase-dolist
        (`(,keys ,expected)
         '(("pi bbr // xinv" "pi bbr // xinv")
           ("x sec par bit" "x sec par bit")
           ("  sec" "  \\section{}") ("par" "\\paragraph{}")
           ("bit" "\\begin{itemize}\n  \\item \n\\end{itemize}")
           ("im" "im") ("tbf" "\\textbf{}")))
      (with-temp-buffer
        (funcall mode)
        (tau-test--type keys)
        (should (equal (buffer-string) expected))))
    (with-temp-buffer
      (funcall mode)
      (insert "\\begin{itemize}\n  \n\\end{itemize}")
      (goto-char (point-min))
      (forward-line)
      (end-of-line)
      (tau-test--type "im")
      (should (looking-back (rx "\\item ") (line-beginning-position)))))
  (with-temp-buffer
    (org-mode)
    (insert "#+begin_src tex\n\n#+end_src\n")
    (goto-char (point-min))
    (forward-line)
    (tau-test--type "sec tbf bal")
    (should (equal (buffer-string) "#+begin_src tex\nsec tbf bal\n#+end_src\n"))))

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
    (tau-math-aas-insert-display)
    (should (chinese-tiger--auto-english-p))
    (should (tau-math-aas-tab))
    (should (eobp))
    (should-not (chinese-tiger--auto-english-p))))

(ert-deftest tau-org-display-immediate-font ()
  (with-temp-buffer
    ;; Enable the same incremental fontification used in a visible file.
    (rename-buffer "tau-display.org" t)
    (org-mode)
    (let ((noninteractive nil)) (font-lock-mode 1))
    (insert "正文")
    (font-lock-ensure)
    (tau-math-aas-insert-display)
    (should (equal (buffer-string) "正文\\[\n\n\\]"))
    (should (bolp))
    (cl-labels ((math-face (pos)
                  (memq 'org-latex-and-related
                        (ensure-list (get-text-property pos 'face)))))
      ;; No manual redisplay or full-buffer refontification after expansion.
      (should (math-face (point)))
      (should (get-text-property (point) 'font-lock-multiline))
      (should-not (math-face 2))
      (tau-test--type "x")
      (should (math-face (1- (point))))
      (font-lock-ensure (line-beginning-position) (line-end-position))
      (should (math-face (1- (point))))
      (delete-char -1)
      (font-lock-ensure (point) (1+ (point)))
      (should (math-face (point)))
      (tau-test--type ";a")
      (font-lock-ensure (line-beginning-position) (line-end-position))
      (should (memq 'tau-org-latex-symbol-face
                    (get-text-property (1- (point)) 'face)))
      (should (tau-math-aas-tab))
      (tau-test--type "z")
      (should-not (math-face (1- (point)))))))

(ert-deftest tau-org-display-leading-minus ()
  (require 'chinese-tiger)
  (dolist (prefix '("-" "- " "  - " "- x + "))
    (with-temp-buffer
      (org-mode)
      (tau-math-aas-insert-display)
      (tau-test--type prefix)
      (should (tau-math-aas--in-math-p))
      (should (chinese-tiger--auto-english-p))
      (tau-test--type "ff;a")
      (should (tau-math-aas-tab))
      (tau-test--type "x")
      (should (equal (buffer-string)
                     (concat "\\[\n" prefix "\\frac{\\alpha}{x}\n\\]")))
      (should (tau-math-aas-tab))
      (should (tau-math-aas-tab))
      (should (eobp))
      (should-not (tau-math-aas--in-math-p)))))

(ert-deftest tau-org-display-minus-list-boundaries ()
  (with-temp-buffer
    (org-mode)
    (insert "正文\\[\n- x\n\\]\n\\[\n- y\n\\]\n- list\n\n"
            "\\[\n- unclosed\n\n#+begin_src text\n\\[\n- code\n\\]\n#+end_src\n")
    (let ((tree (org-element-parse-buffer)))
      (should (equal (org-element-map tree 'latex-fragment
                       (lambda (el) (org-element-property :value el)))
                     '("\\[\n- x\n\\]" "\\[\n- y\n\\]")))
      (should (= 2 (length (org-element-map tree 'item #'identity)))))))

(ert-deftest tau-org-display-minus-typed-closer ()
  (with-temp-buffer
    (org-mode)
    ;; Before the closer arrives, the input method may have queried and
    ;; cached the incomplete paragraph and the apparent list separately.
    (dolist (last-command-event (string-to-list "\\[\n- x\n\\]"))
      (self-insert-command 1)
      (org-element-context))
    (goto-char 2)
    ;; Electric indentation may indent the closing delimiter.
    (let ((fragment (org-element-context)))
      (should (tau-math-aas-org-fragment-p fragment))
      (should (equal (org-element-property :value fragment) (buffer-string))))))

(ert-deftest tau-org-preview-math-packages ()
  (require 'org)
  (require 'org-latex-preview nil t)
  (let ((header (if (featurep 'org-latex-preview)
                    org-latex-preview-preamble
                  org-format-latex-header)))
    (should (string-search "[DEFAULT-PACKAGES]" header))
    (dolist (pkg '("mathtools" "bm" "mathrsfs" "cancel" "physics"))
      (should (string-search (format "\\IfFileExists{%s.sty}{\\usepackage{%s}}{}"
                                     pkg pkg)
                             header)))
    (should (equal header (tau--org-preview-math-header header)))))

(ert-deftest tau-org-protected-text ()
  (dolist (pair '(("#+begin_src text\nx " "y\n#+end_src\n")
                  ("* x " "y") ("| x " "y |") ("~x " "y~") ("[[url][x " "y]]")))
    (with-temp-buffer
      (org-mode)
      (insert (car pair) (cadr pair))
      (goto-char (1+ (length (car pair))))
      (should-error (tau-math-aas-insert-inline) :type 'user-error)
      (should-error (tau-math-aas-insert-display) :type 'user-error)
      (tau-test--type "bal")
      (should (equal (buffer-string) (concat (car pair) "bal" (cadr pair)))))))

(ert-deftest tau-latex-built-in-tab ()
  (with-temp-buffer
    (latex-mode)
    (let ((normal (key-binding (kbd "TAB"))))
      (tau-math-aas-insert-inline)
      (tau-test--type "ff")
      (should (equal (buffer-string) "\\(\\frac{}{}\\)"))
      (should (eq (key-binding (kbd "TAB")) 'tau-math-aas-tab))
      (tau-math-aas-mode -1)
      (should (eq (key-binding (kbd "TAB")) normal)))))

(defun tau-test--preview-alignment (string)
  "Return the alignment target of the first stretch space in STRING."
  (when string
    (cl-loop for i below (length string)
             for display = (get-text-property i 'display string)
             when (eq (car-safe display) 'space)
             return (plist-get (cdr display) :align-to))))

(ert-deftest tau-explicit-math-delimiters ()
  (require 'chinese-tiger)
  (dolist (mode '(org-mode latex-mode))
    (pcase-dolist (`(,text ,math) '(("\\(1\\)" t) ("\\[\n1\n\\]" t)
                                    ("$1$" nil) ("$$1$$" nil)
                                    ("\\begin{equation}\n1\n\\end{equation}" nil)))
      (with-temp-buffer
        (funcall mode)
        (insert text)
        (goto-char (point-min))
        (search-forward "1")
        (should (eq math (tau-math-aas--in-math-p)))
        (should (eq math (and (chinese-tiger--auto-english-p) t)))
        (when (eq mode 'org-mode)
          (font-lock-ensure)
          (let ((faces (ensure-list (get-text-property (1- (point)) 'face))))
            (should (eq math (and (memq 'tau-org-latex-number-face faces) t)))))
        (tau-test--type ";a")
        (should (string-search (if math "\\alpha" ";a") (buffer-string)))
        (should (eq math (tau-math-aas-tab)))))))

(ert-deftest tau-org-display-math-centering ()
  (dolist (text '("\\[\nx\n\\]" "  \\[x\\]"))
    (with-temp-buffer
      (org-mode)
      (insert text)
      (let ((ov (make-overlay (point-min) (point-max)))
            (image '(image :type svg :file "x.svg")))
        (overlay-put ov 'org-overlay-type 'org-latex-overlay)
        (overlay-put ov 'display image)
        (org-latex-preview-center-mode 1)
        (should (equal (tau-test--preview-alignment (overlay-get ov 'before-string))
                       (list '- 'center (cons 0.5 image))))
        (overlay-put ov 'before-string "diagnostic")
        (org-latex-preview-center-mode -1)
        (should (equal (overlay-get ov 'before-string) "diagnostic"))))))

(ert-deftest tau-org-preview-window-geometry ()
  ;; Batch Emacs displays the underlying text in place of the image.
  ;; Use its width as a stand-in, but let redisplay resolve the actual
  ;; spacer against a window with asymmetric writing margins.
  (save-window-excursion
    (with-temp-buffer
      (set-window-buffer nil (current-buffer))
      (insert "\\[123456789012\\]")
      (let ((ov (make-overlay (point-min) (point-max)))
            (image '(image :type pbm :data "P1\n4 1\n1 1 1 1\n")))
        (overlay-put ov 'org-overlay-type 'org-latex-overlay)
        (overlay-put ov 'display image)
        (let ((width (car (window-text-pixel-size nil 1 (point-max) t))))
          (cl-letf (((symbol-function 'display-graphic-p) (lambda (&rest _) t)))
            (org-latex-preview-center-mode 1)
            (dolist (live '(nil t))
              (when live
                (overlay-put ov 'display nil)
                (overlay-put ov 'org-view-text t)
                (overlay-put ov 'org-preview-image image)
                (overlay-put ov 'after-string
                             (concat "\n" (propertize (buffer-string) 'display image)))
                (tau--org-latex-preview-center ov))
              (dolist (margins '((6 10) (3 5)))
                (apply #'set-window-margins nil margins)
                (let ((right (car (window-text-pixel-size nil 1 (point-max) t))))
                  (should (<= (abs (- (* 2 right) width (window-body-width nil t))) 1)))
                ;; Repeated updates must not include the old pad in the width.
                (run-hooks 'text-scale-mode-hook)))))))))

(ert-deftest tau-org-preview-display-box ()
  (pcase-dolist (`(,text ,compact)
                 '(("\\[\\sin x\\cos y = 1\\]" "\\(\\displaystyle \\sin x\\cos y = 1\\)")
                   ("\\[x\\tag{1}\\]" nil)
                   ("\\[\\begin{split}a&=b\\end{split}\\]" nil)
                   ("\\[ \\]" nil)
                   ("\\(x\\)" nil)))
    (with-temp-buffer
      (org-mode)
      (insert text)
      (goto-char 2)
      (let* ((element (org-element-context))
             (preview (tau--org-latex-preview-compact element)))
        (should (equal (org-element-property :value preview) (or compact text)))
        (should (equal (org-element-property :value element) text))
        (should (equal (buffer-string) text))))))

(defun tau-test--check-preview (ov block &optional live)
  "Check OV's alignment for BLOCK or inline math, optionally while LIVE."
  (let ((string (overlay-get ov (if live 'after-string 'before-string)))
        (image (overlay-get ov (if live 'org-preview-image 'display))))
    (should (eq (car-safe image) 'image))
    (should (equal (tau-test--preview-alignment string)
                   (and block (list '- 'center (cons 0.5 image)))))
    (when live
      (should-not (overlay-get ov 'before-string))
      (should (eq block (string-prefix-p "\n" string)))
      (should (eq image (get-text-property (1- (length string)) 'display string))))))

(ert-deftest tau-org-preview-engine-centering ()
  ;; Use real Org overlays, without running TeX or loading an image.
  (pcase-dolist (`(,text ,block) '(("\\[\nx\n\\]" t) ("\\[x\\]" t) ("\\(x\\)" nil)))
    (with-temp-buffer
      (insert text "\n")
      (org-mode)
      (cl-letf (((symbol-function 'display-images-p) (lambda (&rest _) t))
                ((symbol-function 'executable-find) (lambda (name &rest _) name)))
        (tau--org-enable-preview))
      (let ((end (1- (point-max))))
        (if (fboundp 'org--make-preview-overlay)
            (org--make-preview-overlay 1 end "x.png" "png")
          (org-latex-preview--update-overlay
           (org-latex-preview--ensure-overlay 1 end) '("x.png" :image-type png))))
      (let ((ov (car (overlays-at 1))))
        (tau-test--check-preview ov block)
        (when (bound-and-true-p org-latex-preview-mode)
          (org-latex-preview-mode--handle-pre-cursor)
          (goto-char 2)
          (org-latex-preview-mode--handle-post-cursor)
          (tau-test--check-preview ov block t)
          (org-latex-preview--update-overlay ov '("y.png" :image-type png))
          (tau-test--check-preview ov block t)
          (org-latex-preview-center-mode -1)
          (should-not (tau-test--preview-alignment (overlay-get ov 'after-string)))
          (org-latex-preview-center-mode 1)
          (org-latex-preview-mode--handle-pre-cursor)
          (goto-char (point-max))
          (org-latex-preview-mode--handle-post-cursor)
          (should-not (overlay-get ov 'after-string))
          (tau-test--check-preview ov block))
        (org-latex-preview-center-mode -1)
        (should-not (overlay-get ov 'before-string))))))

(ert-deftest tau-org-preview-only-explicit-math ()
  (with-temp-buffer
    (insert "$x$ and $$y$$ and \\(a\\)\n\n\\[\nb\n\\]\n\n"
            "\\begin{equation}\nc\n\\end{equation}\n\n"
            "#+begin_src text\n\\[d\\]\n#+end_src\n")
    (org-mode)
    (require 'org-latex-preview nil t)
    (let (rendered)
      (cl-letf (((symbol-function 'display-graphic-p) (lambda (&rest _) t))
                ((symbol-function 'org-format-latex)
                 (lambda (_ beg end &rest _)
                   (push (buffer-substring-no-properties beg end) rendered)))
                ((symbol-function 'org-latex-preview-place)
                 (lambda (_ entries &rest _)
                   (dolist (entry entries) (push (nth 2 entry) rendered)))))
        (goto-char 2)
        (org-latex-preview)
        (should-not rendered)
        (org-latex-preview '(16))
        (should (equal (nreverse rendered)
                       (list "\\(a\\)" (if (fboundp 'org--make-preview-overlay)
                                          "\\[\nb\n\\]"
                                        "\\(\\displaystyle \nb\n\\)"))))))))

(ert-deftest tau-org-display-preview-trigger ()
  (dolist (shortcut '(t nil))
    (with-temp-buffer
      (org-mode)
      (cl-letf (((symbol-function 'display-images-p) (lambda (&rest _) t))
                ((symbol-function 'executable-find) (lambda (name &rest _) name)))
        (tau--org-enable-preview))
      (let (preview)
        (cl-letf (((symbol-function 'org-latex-preview-place)
                   (lambda (_ entries &rest _) (setq preview (nth 2 (car entries)))))
                  ((symbol-function 'org-latex-preview)
                   (lambda ()
                     (setq preview (org-element-property :value (org-element-context))))))
          (if shortcut
              (progn
                (tau-math-aas-insert-display)
                (should-not preview)
                (tau-test--type "x"))
            (tau-test--type "\\[\nx\n\\]"))
          (if (bound-and-true-p org-latex-preview-mode)
              (progn
                (goto-char 4)
                (should (get-char-property (point) 'org-view-text))
                (org-latex-preview-live--regenerate))
            (let ((this-command (key-binding (if shortcut (kbd "TAB") "]"))))
              (when shortcut (should (tau-math-aas-tab)))
              (should (memq #'tau--org-latex-preview-on-close post-command-hook))
              (tau--org-latex-preview-on-close)))
          (should (equal (buffer-string) "\\[\nx\n\\]"))
          (should (equal preview (if (bound-and-true-p org-latex-preview-mode)
                                     "\\(\\displaystyle \nx\n\\)"
                                   "\\[\nx\n\\]"))))))))

(ert-deftest tau-org-preview-background-update ()
  (skip-unless (require 'org-latex-preview nil t))
  (with-temp-buffer
    (org-mode)
    (insert "\\[x\\]")
    (org-latex-preview-center-mode 1)
    (let ((ov (org-latex-preview--ensure-overlay (point-min) (point-max))))
      (with-temp-buffer
        (org-latex-preview--update-overlay ov '("x.png" :image-type png)))
      (should (overlay-get ov 'before-string))
      (org-latex-preview-center-mode -1)
      (org-latex-preview--update-overlay ov '("y.png" :image-type png))
      (should-not (overlay-get ov 'before-string)))))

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

(ert-deftest tau-org-pretty-inherits-programming-font ()
  (with-temp-buffer
    (org-mode)
    (tau-org-pretty-mode -1)
    (let ((faces (copy-tree face-remapping-alist)))
      ;; Exercise the graphical path even in a batch session.
      (cl-letf (((symbol-function 'display-graphic-p) (lambda (&rest _) t))
                ((symbol-function 'find-font) (lambda (&rest _) t)))
        (tau-org-pretty-mode 1))
      (should (equal faces face-remapping-alist))
      (should (equal line-spacing tau-org-pretty-line-spacing)))))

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

(ert-deftest tau-tiger-org-keyword-values ()
  (require 'chinese-tiger)
  (with-temp-buffer
    (org-mode)
    ;; A complete keyword is an Org element even in the middle of its value.
    (insert "  #+TITLE: 已有标题\n")
    (goto-char (point-min))
    (search-forward "#+")
    (should (chinese-tiger--auto-english-p))
    (search-forward ":")
    (should-not (chinese-tiger--auto-english-p))
    (forward-char)
    (should-not (chinese-tiger--auto-english-p))
    (insert "中文 ")
    (should (chinese-tiger--auto-english-p))
    (insert "Emacs ")
    (should-not (chinese-tiger--auto-english-p)))
  (dolist (line '("#+title: " "#+MY_KEY-1:中文" "#+caption: English "))
    (with-temp-buffer
      (org-mode)
      (insert line)
      (should-not (chinese-tiger--auto-english-p))))
  (dolist (line '("#+" "#+begin_src emacs-lisp :results " ":ID: "))
    (with-temp-buffer
      (org-mode)
      (insert line)
      (should (chinese-tiger--auto-english-p)))))

(ert-deftest tau-tiger-org-space-switch ()
  (with-temp-buffer
    (org-mode)
    (activate-input-method "chinese-tiger")
    (unwind-protect
        (progn
          ;; The first space selects 来.  Only the next one enters the buffer.
          (let ((unread-command-events (list ?\s)))
            (apply #'insert (funcall input-method-function ?a)))
          (should (equal (buffer-string) "来"))
          (should-not (chinese-tiger--auto-english-p))
          (apply #'insert (funcall input-method-function ?\s))
          (chinese-tiger--update-indicator)
          (should (equal current-input-method-title "虎·英"))
          (dolist (key (string-to-list "emacs "))
            (apply #'insert (funcall input-method-function key)))
          (chinese-tiger--update-indicator)
          (should (equal (buffer-string) "来 emacs "))
          (should (equal current-input-method-title "虎"))
          (should (equal (funcall input-method-function ?,) '(?，)))
          (delete-char -1)
          (should (chinese-tiger--auto-english-p))
          (goto-char (point-min))
          (should-not (chinese-tiger--auto-english-p)))
      (deactivate-input-method))))

(ert-deftest tau-tiger-org-space-boundaries ()
  (require 'chinese-tiger)
  (dolist (line '(" " "  " "3 " "中文\n " "中文\t" "#+title: "))
    (with-temp-buffer
      (org-mode)
      (insert line)
      (should-not (chinese-tiger--auto-english-p))))
  (dolist (text '("\\(x \\)" "#+begin_src emacs-lisp\nx \n#+end_src\n" "~x y~"))
    (with-temp-buffer
      (org-mode)
      (insert text)
      (goto-char (point-min))
      (search-forward "x ")
      (should (chinese-tiger--auto-english-p))))
  (with-temp-buffer
    (text-mode)
    (insert "中文 ")
    (should-not (chinese-tiger--auto-english-p))))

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
