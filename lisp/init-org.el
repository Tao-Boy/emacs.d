;;; init-org.el --- Org, capture and agenda -*- lexical-binding: t; -*-

;;; Commentary:

;; Org loads on first use: visiting an Org file, capture or agenda.
;; Use bundled Org offline or the pinned development version for live
;; previews.  Notes use standard Org headings and file/id links.

;;; Code:

;;;; Layered LaTeX math highlighting inside Org buffers

(defface tau-org-latex-delim-face
  '((t :inherit shadow))
  "Face for LaTeX math delimiters and alignment markers in Org."
  :group 'org-faces)

(defface tau-org-latex-struct-face
  '((t :inherit font-lock-keyword-face))
  "Face for structural LaTeX commands and big operators in Org."
  :group 'org-faces)

(defface tau-org-latex-symbol-face
  '((t :inherit font-lock-function-name-face))
  "Face for Greek letters and common math/physics symbols in Org."
  :group 'org-faces)

(defface tau-org-latex-command-face
  '((t :inherit font-lock-type-face))
  "Face for general LaTeX macros and functions in Org math."
  :group 'org-faces)

(defface tau-org-latex-operator-face
  '((t :inherit font-lock-operator-face))
  "Face for subscripts, superscripts and math operators in Org."
  :group 'org-faces)

(defface tau-org-latex-brace-face
  '((t :inherit font-lock-bracket-face))
  "Face for braces and parentheses in Org math."
  :group 'org-faces)

(defface tau-org-latex-number-face
  '((t :inherit font-lock-number-face))
  "Face for numeric literals in Org math."
  :group 'org-faces)

(defun tau--org-latex-match (regexp limit)
  "Search for REGEXP up to LIMIT only inside `org-latex-and-related' text."
  (let (found)
    (while (and (not found) (re-search-forward regexp limit t))
      (let ((face (get-text-property (match-beginning 0) 'face)))
        (when (or (eq face 'org-latex-and-related)
                  (and (listp face) (memq 'org-latex-and-related face)))
          (setq found t))))
    found))

(defun tau--org-latex-matcher (regexp)
  "Return a font-lock matcher for REGEXP restricted to Org LaTeX fragments."
  (lambda (limit)
    (tau--org-latex-match regexp limit)))

(defvar tau--org-latex-font-lock-keywords nil
  "Cached font-lock rules for layered LaTeX highlighting in Org buffers.")

(defun tau--org-setup-latex-font-lock ()
  "Install layered font-lock rules for LaTeX fragments in the current Org buffer."
  (unless tau--org-latex-font-lock-keywords
    (let* ((struct-re
            (concat "\\\\"
                    (regexp-opt
                     '("begin" "end" "left" "right"
                       "big" "Big" "bigg" "Bigg"
                       "bigl" "bigr" "Bigl" "Bigr" "biggl" "biggr" "Biggl" "Biggr"
                       "frac" "dfrac" "tfrac" "cfrac" "sqrt"
                       "sum" "prod" "coprod" "int" "iint" "iiint" "oint"
                       "lim" "limsup" "liminf" "sup" "inf" "max" "min" "arg"
                       "over" "atop" "stackrel" "underset" "overset")
                     t)
                    "\\>"))
           (symbol-re
            (concat "\\\\"
                    (regexp-opt
                     '("alpha" "beta" "gamma" "delta" "epsilon" "varepsilon"
                       "zeta" "eta" "theta" "vartheta" "iota" "kappa" "lambda"
                       "mu" "nu" "xi" "pi" "varpi" "rho" "varrho" "sigma"
                       "varsigma" "tau" "upsilon" "phi" "varphi" "chi" "psi" "omega"
                       "Gamma" "Delta" "Theta" "Lambda" "Xi" "Pi" "Sigma"
                       "Upsilon" "Phi" "Psi" "Omega"
                       "hbar" "ell" "partial" "nabla" "infty" "dagger"
                       "times" "cdot" "cdots" "ldots" "vdots" "ddots"
                       "otimes" "oplus" "pm" "mp" "to" "rightarrow" "leftarrow"
                       "leftrightarrow" "mapsto" "implies" "iff" "approx" "equiv"
                       "sim" "simeq" "cong" "propto" "leq" "le" "geq" "ge" "neq" "ne"
                       "in" "notin" "subset" "subseteq" "cup" "cap" "forall" "exists"
                       "langle" "rangle" "bra" "ket" "braket")
                     t)
                    "\\>")))
      ;; Order matters: all rules use `prepend' so `org-latex-and-related' stays
      ;; in the face list for subsequent rules, while later rules take priority.
      (setq tau--org-latex-font-lock-keywords
            `((,(tau--org-latex-matcher "\\\\[A-Za-z]+")
               0 'tau-org-latex-command-face prepend)
              (,(tau--org-latex-matcher symbol-re)
               0 'tau-org-latex-symbol-face prepend)
              (,(tau--org-latex-matcher struct-re)
               0 'tau-org-latex-struct-face prepend)
              (,(tau--org-latex-matcher "\\\\\\(?:begin\\|end\\){\\([^}]+\\)}")
               1 'tau-org-latex-command-face prepend)
              (,(tau--org-latex-matcher "[][{}()]")
               0 'tau-org-latex-brace-face prepend)
              (,(tau--org-latex-matcher "\\\\[][()\\\\]\\|\\$\\|&")
               0 'tau-org-latex-delim-face prepend)
              (,(tau--org-latex-matcher "[=_+<>*/^-]")
               0 'tau-org-latex-operator-face prepend)
              (,(tau--org-latex-matcher "\\<[0-9]+\\(?:\\.[0-9]+\\)?\\>")
               0 'tau-org-latex-number-face prepend)))))
  (font-lock-add-keywords nil tau--org-latex-font-lock-keywords 'append)
  (when font-lock-mode
    (font-lock-flush)))

;;;; Org

(use-package org
  :ensure nil
  :defer t
  :bind (("C-c l" . org-store-link)
         ("C-c c" . org-capture)
         ("C-c a" . org-agenda))
  :hook ((org-mode . visual-line-mode)
         (org-mode . visual-wrap-prefix-mode)
         (org-mode . tau--org-setup-latex-font-lock))
  :custom
  (org-directory "~/org/")
  ;; Relative file names below are resolved against `org-directory'.
  ;; Only the inbox and the task list are in the agenda: scanning the
  ;; (potentially thousands of) notes would make it slow.
  (org-agenda-files '("inbox.org" "tasks.org"))
  (org-capture-templates
   '(("i" "Inbox" entry (file "inbox.org")
      "* %?\n:PROPERTIES:\n:CREATED: %U\n:END:\n")
     ("t" "Task" entry (file "tasks.org")
      "* TODO %?\n:PROPERTIES:\n:CREATED: %U\n:END:\n")
     ("n" "Note" entry (file "notes.org")
      "* %?\n:PROPERTIES:\n:CREATED: %U\n:END:\n")))

  ;; Startup.
  (org-startup-folded 'content)
  (org-startup-indented nil)
  (org-adapt-indentation nil)
  (org-startup-with-latex-preview nil)
  (org-startup-with-link-previews t)        ; Org 9.8+ name of inline images.

  ;; Appearance.  Emphasis markers stay visible for plain-text editing,
  ;; with richer Gruvbox-harmonized colors for emphasis and blocks.
  (org-ellipsis " …")
  (org-hide-emphasis-markers nil)
  (org-cycle-separator-lines 2)
  (org-fontify-quote-and-verse-blocks t)
  (org-fontify-done-headline t)
  (org-fontify-whole-heading-line t)
  (org-emphasis-alist
   '(("*" (:foreground "#fe8019" :weight bold))
     ("/" (:foreground "#d3869b" :slant italic))
     ("_" (:foreground "#8ec07c" :underline t))
     ("=" org-verbatim verbatim)
     ("~" org-code verbatim)
     ("+" (:foreground "#928374" :strike-through t))))

  ;; Editing.
  (org-special-ctrl-a/e t)
  (org-special-ctrl-k t)
  (org-return-follows-link t)

  ;; Source blocks.
  (org-src-fontify-natively t)
  (org-src-tab-acts-natively t)
  (org-src-preserve-indentation t)
  (org-src-content-indentation 0)          ; Org 9.8+ name.

  ;; Logging.
  (org-log-done 'time)
  (org-log-into-drawer t)

  ;; Mathematics.  LaTeX stays plain text when editing: \alpha is not
  ;; displayed as α and x_{i} is not raised; fragments are layered-colored.
  ;; `org-use-sub-superscripts' set to {} means only x_{i} is a subscript
  ;; on export, so identifiers such as wave_function or R_s stay plain text.
  (org-highlight-latex-and-related '(latex script entities))
  (org-pretty-entities nil)
  (org-use-sub-superscripts '{})
  :config
  ;; Register the built-in id link type for existing [[id:UUID]] links.
  (require 'org-id))

;;;; LaTeX previews (bundled Org and the async/live preview engine)

(defvar org-preview-latex-default-process)
(defvar org-preview-latex-process-alist)
(defvar org-latex-preview-process-default)
(defvar org-latex-preview-process-alist)
(defvar org-latex-preview-mode-display-live)
(defvar org-latex-preview-mode-update-delay)
(declare-function org-latex-preview-mode "org-latex-preview" (&optional arg))

(defun tau--org-latex-preview-uncenter (ov)
  "Remove only the padding we installed on OV, preserving Org diagnostics."
  (pcase (overlay-get ov 'tau-centering)
    (`(,prop ,padded ,original)
     (when (eq (overlay-get ov prop) padded)
       (overlay-put ov prop original))
     (overlay-put ov 'tau-centering nil))))

(defun tau--org-latex-display-math-p (ov)
  "Return non-nil if OV starts with a display math delimiter."
  (save-excursion
    (save-restriction
      (widen)
      (goto-char (overlay-start ov))
      (looking-at-p (rx (* blank) (or "\\[" "$$" "\\begin{"))))))

(defun tau--org-latex-preview-center (ov)
  "Center the image in OV without moving the LaTeX source during editing."
  (when-let* ((buf (overlay-buffer ov))
              ((buffer-local-value 'org-latex-preview-center-mode buf)))
    (tau--org-latex-preview-uncenter ov)
    (let* ((display (overlay-get ov 'display))
           (live (and (not display) (overlay-get ov 'org-view-text)))
           (prop (if live 'after-string 'before-string))
           (original (overlay-get ov prop))
           (img (if live (overlay-get ov 'org-preview-image) display)))
      (when (and (eq (car-safe img) 'image)
                 (if live
                     (and (stringp original) (> (length original) 0)
                          (eq img (get-text-property (1- (length original))
                                                     'display original)))
                   (null original))
                 (with-current-buffer buf (tau--org-latex-display-math-p ov)))
        ;; As for Org image links, redisplay resolves the center per window.
        ;; Org updates the last character of its live string in place.  Keep
        ;; that string intact and rebuild our copy on each update.
        (let* ((align `(space :align-to (- center (0.5 . ,img))))
               (pad (propertize " " 'face 'default 'display align))
               (padded (if live
                           (concat "\n" pad (string-remove-prefix "\n" original))
                         pad)))
          (overlay-put ov 'tau-centering (list prop padded original))
          (overlay-put ov prop padded))))))

(define-minor-mode org-latex-preview-center-mode
  "Center display equations while previewing them in this buffer."
  :global nil
  (save-restriction
    (widen)
    (dolist (ov (overlays-in (point-min) (point-max)))
      (when (eq (overlay-get ov 'org-overlay-type) 'org-latex-overlay)
        (if org-latex-preview-center-mode
            (tau--org-latex-preview-center ov)
          (tau--org-latex-preview-uncenter ov))))))

(defun tau--org-latex-preview-created (beg _end &rest _)
  "Center the preview just created at BEG by bundled Org."
  (when org-latex-preview-center-mode
    (dolist (ov (overlays-at beg))
      (when (eq (overlay-get ov 'org-overlay-type) 'org-latex-overlay)
        (tau--org-latex-preview-center ov)))))

(with-eval-after-load 'org
  ;; Org 9.8 creates the overlay directly, without preview hooks.
  (when (fboundp 'org--make-preview-overlay)
    (advice-add 'org--make-preview-overlay :after #'tau--org-latex-preview-created)))

(defun tau--org-enable-preview ()
  "Enable centering and available live previews with a usable TeX toolchain."
  (when (display-images-p)
    (let* ((live (and (require 'org-latex-preview nil t)
                      (fboundp 'org-latex-preview-mode)))
           (process (if live
                        (alist-get org-latex-preview-process-default
                                   org-latex-preview-process-alist)
                      (alist-get org-preview-latex-default-process
                                 org-preview-latex-process-alist)))
           (programs (plist-get process :programs)))
      (when (and programs (seq-every-p #'executable-find programs))
        (when live (org-latex-preview-mode 1))
        (org-latex-preview-center-mode 1)))))

(with-eval-after-load 'org-latex-preview
  ;; Async callbacks can run outside the overlay's buffer.  Check its
  ;; buffer-local mode in the callback, after Org has updated the image.
  (dolist (hook '(org-latex-preview-overlay-open-functions
                  org-latex-preview-overlay-close-functions
                  org-latex-preview-overlay-update-functions))
    (add-hook hook #'tau--org-latex-preview-center 90))
  (setq org-latex-preview-mode-display-live t
        org-latex-preview-mode-update-delay 0.25))

(add-hook 'org-mode-hook #'tau--org-enable-preview)

(use-package tau-org-pretty
  :ensure nil
  :hook (org-mode . tau-org-pretty-mode))

(provide 'init-org)
;;; init-org.el ends here
