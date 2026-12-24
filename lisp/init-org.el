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

(defun tau--org-empty-display-face ()
  "Fontify an empty display template in Org prose until it has content."
  ;; Org skips fragments containing a blank line.  Mark both delimiters
  ;; and the blank line together so the first edit refontifies all three.
  (save-excursion
    (save-match-data
      (goto-char (match-beginning 0))
      (when (and (not (eq (char-before) ?\\))
                 (eq (org-element-type (org-element-context)) 'paragraph))
        '(face org-latex-and-related font-lock-multiline t)))))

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
            `((,(rx "\\[\n" (* blank) "\n" (* blank) "\\]")
               0 (tau--org-empty-display-face) prepend)
              (,(tau--org-latex-matcher "\\\\[A-Za-z]+")
               0 'tau-org-latex-command-face prepend)
              (,(tau--org-latex-matcher symbol-re)
               0 'tau-org-latex-symbol-face prepend)
              (,(tau--org-latex-matcher struct-re)
               0 'tau-org-latex-struct-face prepend)
              (,(tau--org-latex-matcher "\\\\\\(?:begin\\|end\\){\\([^}]+\\)}")
               1 'tau-org-latex-command-face prepend)
              (,(tau--org-latex-matcher "[][{}()]")
               0 'tau-org-latex-brace-face prepend)
              (,(tau--org-latex-matcher "\\\\[][()\\\\]\\|&")
               ;; Text typed just past a closer belongs to the prose again.
               0 (if (memq (char-before (match-end 0)) '(?\] ?\)))
                     '(face tau-org-latex-delim-face
                            rear-nonsticky (face font-lock-multiline))
                   'tau-org-latex-delim-face)
               prepend)
              (,(tau--org-latex-matcher "[=_+<>*/^-]")
               0 'tau-org-latex-operator-face prepend)
              (,(tau--org-latex-matcher "\\<[0-9]+\\(?:\\.[0-9]+\\)?\\>")
               0 'tau-org-latex-number-face prepend)))))
  (font-lock-add-keywords nil tau--org-latex-font-lock-keywords 'append)
  (when font-lock-mode
    (font-lock-flush)))

;;;; Org

(defvar org-format-latex-options)
(defvar org-highlight-latex-matchers)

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
  (org-highlight-latex-and-related '(latex))
  (org-pretty-entities nil)
  (org-use-sub-superscripts '{})
  :config
  ;; Bundled Org reads the matchers from the legacy options plist.
  (let ((matchers '("\\(" "\\[")))
    (if (fboundp 'org--make-preview-overlay)
        (setq org-format-latex-options
              (plist-put (copy-sequence org-format-latex-options) :matchers matchers))
      (setq org-highlight-latex-matchers matchers)))
  ;; Register the built-in id link type for existing [[id:UUID]] links.
  (require 'org-id))

;;;; LaTeX previews (bundled Org and the async/live preview engine)

(defvar org-preview-latex-default-process)
(defvar org-preview-latex-process-alist)
(defvar org-format-latex-header)
(defvar org-latex-preview-preamble)
(defvar org-latex-preview-process-default)
(defvar org-latex-preview-process-alist)
(defvar org-latex-preview-mode-display-live)
(defvar org-latex-preview-mode-update-delay)
(autoload 'tau-math-aas-org-fragment-p "tau-math-aas")
(declare-function org-add-props "org-macs" (string plist &rest props))
(declare-function org-element-cache-refresh "org-element" (pos))
(declare-function org-element-context "org-element" (&optional element))
(declare-function org-element-copy "org-element-ast" (datum &optional keep-contents))
(declare-function org-element-put-property "org-element-ast" (node property value))
(declare-function org-element-type "org-element-ast" (node &optional anonymous))
(declare-function org-element--property "org-element-ast")
(declare-function org-element--property-idx "org-element-ast" (property))
(declare-function org-latex-preview "org" (&optional arg))
(declare-function org-latex-preview-mode "org-latex-preview" (&optional arg))

(defun tau--org-display-minus (parse limit affiliated)
  "Keep a leading minus in a paired display when calling paragraph PARSE."
  ;; Org ends a paragraph before a line beginning with "- " or a lone
  ;; "-".  Only continue across this boundary directly after a display
  ;; opener, and only if the continuation contains the matching closer.
  (let ((start (point))
        (paragraph (funcall parse limit affiliated)))
    (save-excursion
      (save-match-data
        (while-let ((end (org-element-property :contents-end paragraph))
                    ((< end limit))
                    ((goto-char end))
                    ((looking-at-p (rx (* blank) "-" (or blank eol))))
                    ((save-excursion
                       (forward-line -1)
                       (and (re-search-forward (rx "\\[" (* blank) eol) end t)
                            (>= (match-beginning 0) start)
                            (not (eq (char-before (match-beginning 0)) ?\\)))))
                    (tail (funcall parse limit (list end)))
                    ((re-search-forward (rx "\\" (any "[]"))
                                        (org-element-property :contents-end tail) t))
                    ((eq (char-before) ?\])))
          (dolist (prop '(:contents-end :end :post-blank))
            (org-element-put-property paragraph prop (org-element-property prop tail))))))
    paragraph))

(defun tau--org-refresh-display-minus (beg end _old)
  "Recheck the opener when typing a closer after a cached Org list."
  (when (and (< beg end) (eq (char-before end) ?\])
             (eq (char-before (1- end)) ?\\))
    (save-excursion
      (save-match-data
        (goto-char (- end 2))
        (when (and (re-search-backward (rx (or (seq bol (* blank) eol)
                                               (seq "\\" (any "[]")))) nil t)
                   (looking-at-p (rx "\\[" (* blank) "\n" (* blank) "-" (or blank eol))))
          (org-element-cache-refresh (point)))))))

(with-eval-after-load 'org-element
  (advice-add 'org-element-paragraph-parser :around #'tau--org-display-minus)
  ;; Refresh after the cache records the edit, before live preview reads it.
  (advice-add 'org-element--cache-after-change :after #'tau--org-refresh-display-minus))

(defun tau--org-preview-math-header (header)
  "Extend preview HEADER without changing document export packages."
  ;; Keep Org's default AMS packages.  A minimal TeX installation may
  ;; lack optional packages, which should not break unrelated formulas.
  (dolist (package '("mathtools" "bm" "mathrsfs" "cancel" "physics") header)
    (let ((line (format "\\IfFileExists{%s.sty}{\\usepackage{%s}}{}"
                        package package)))
      (unless (string-search line header)
        (setq header (concat header "\n" line))))))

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
      (looking-at-p (rx (* blank) "\\[")))))

(defun tau--org-latex-preview-alignment (ov img live-string)
  "Return an alignment target for OV's IMG or its LIVE-STRING."
  ;; Org scales images in em units.  Measuring the image in the spacer's
  ;; face can give a different width from the one in the actual overlay.
  ;; Measure before adding padding.  Redisplay resolves center per window.
  (with-current-buffer (overlay-buffer ov)
    (if-let* ((win (get-buffer-window (current-buffer) t))
              ((display-graphic-p (window-frame win)))
              (width (if live-string
                         (string-pixel-width live-string (current-buffer))
                       (car (window-text-pixel-size
                             win (overlay-start ov) (overlay-end ov) t))))
              ((> width 0)))
        `(- center (,(floor width 2)))
      ;; Async previews may finish while their buffer has no window.
      `(- center (0.5 . ,img)))))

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
        ;; Org updates the last character of its live string in place.  Keep
        ;; that string intact and rebuild our copy on each update.
        (let* ((align (tau--org-latex-preview-alignment ov img (and live original)))
               (pad (propertize " " 'face 'default 'display `(space :align-to ,align)))
               (padded (if live
                           (concat "\n" pad (string-remove-prefix "\n" original))
                         pad)))
          (overlay-put ov 'tau-centering (list prop padded original))
          (overlay-put ov prop padded))))))

(defun tau--org-latex-preview-recenter ()
  "Refresh the padding of existing previews after a scale or mode change."
  (save-restriction
    (widen)
    (dolist (ov (overlays-in (point-min) (point-max)))
      (when (eq (overlay-get ov 'org-overlay-type) 'org-latex-overlay)
        (if org-latex-preview-center-mode
            (tau--org-latex-preview-center ov)
          (tau--org-latex-preview-uncenter ov))))))

(define-minor-mode org-latex-preview-center-mode
  "Center display equations while previewing them in this buffer."
  :global nil
  (if org-latex-preview-center-mode
      (add-hook 'text-scale-mode-hook #'tau--org-latex-preview-recenter nil t)
    (remove-hook 'text-scale-mode-hook #'tau--org-latex-preview-recenter t))
  (tau--org-latex-preview-recenter))

(defun tau--org-latex-preview-created (beg _end &rest _)
  "Center the preview just created at BEG by bundled Org."
  (when org-latex-preview-center-mode
    (dolist (ov (overlays-at beg))
      (when (eq (overlay-get ov 'org-overlay-type) 'org-latex-overlay)
        (tau--org-latex-preview-center ov)))))

(defun tau--org-latex-preview-region (preview beg end)
  "Pass only explicit math fragments in BEG..END to bundled Org's PREVIEW."
  ;; Org 9.8 hard-codes its own search in `org-format-latex'.  Restrict
  ;; buffer previews here so that exporting still uses Org's normal parser.
  (save-excursion
    (goto-char beg)
    (while (and (< (point) end) (re-search-forward (rx (or "\\(" "\\[")) end t))
      (let ((start (match-beginning 0))
            (elem (org-element-context)))
        (when (and (tau-math-aas-org-fragment-p elem)
                   (= start (org-element-property :begin elem)))
          (goto-char (- (org-element-property :end elem)
                        (org-element-property :post-blank elem)))
          (funcall preview start (point)))))))

(defun tau--org-latex-preview-on-close ()
  "Preview a completed formula after typing its closer or jumping past it."
  (when (and (memq this-command '(org-self-insert-command self-insert-command
                                  org-cycle tau-math-aas-tab))
             (memq (char-before) '(?\) ?\]))
             (eq (char-before (1- (point))) ?\\)
             (not (bound-and-true-p untrusted-content)))
    (save-excursion
      (backward-char)
      (let ((elem (org-element-context)))
        (when (and (tau-math-aas-org-fragment-p elem)
                   (not (eq (get-char-property (point) 'org-overlay-type)
                            'org-latex-overlay))
                   (string-match-p (rx (not (any " \t\r\n")))
                                   (substring (org-element-property :value elem) 2 -2)))
          (org-latex-preview))))))

(with-eval-after-load 'org
  ;; Org 9.8 creates the overlay directly, without preview hooks.
  (when (fboundp 'org--make-preview-overlay)
    (with-suppressed-warnings ((obsolete org-format-latex-header))
      (setq org-format-latex-header
            (tau--org-preview-math-header org-format-latex-header)))
    (advice-add 'org--latex-preview-region :around #'tau--org-latex-preview-region)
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
        (if live
            (org-latex-preview-mode 1)
          (add-hook 'post-command-hook #'tau--org-latex-preview-on-close nil t))
        (org-latex-preview-center-mode 1)))))

(defun tau--org-latex-preview-compact (element)
  "Give Org's preview.sty renderer a tight box for display math in ELEMENT."
  ;; A regular display occupies the entire TeX line.  Keep display style
  ;; but typeset just the formula, without changing Org's cached syntax
  ;; tree, the source text, or the value used for export.  Keep a real
  ;; display for constructs that require one, e.g. equation tags.
  (if-let* ((value (org-element-property :value element))
            ((string-prefix-p "\\[" value))
            ((string-suffix-p "\\]" value))
            (body (substring value 2 -2))
            ((not (string-blank-p body)))
            ((not (string-match-p
                   (rx "\\" (or (seq (or "tag" "eqno" "leqno") word-end)
                                "begin{split}"))
                   body))))
      (org-element-put-property (org-element-copy element) :value
                                (concat "\\(\\displaystyle " body "\\)"))
    element))

(defun tau--org-latex-preview-math (place process elements)
  "Ask Org to PLACE only supported math ELEMENTS using PROCESS."
  (when-let* ((math (seq-filter #'tau-math-aas-org-fragment-p elements)))
    (funcall place process (mapcar #'tau--org-latex-preview-compact math))))

(defun tau--org-latex-preview-track-p (type _pos)
  "Track explicit math fragments but skip standalone LaTeX environments."
  (eq type 'latex-fragment))

(defun tau--org-latex-preview-detect (detect beg end old)
  "Let DETECT see the opening delimiter when filling a blank display line."
  ;; The empty line in the dm template splits the paragraph.  Org cannot
  ;; parse the pair until the first edit, which contains no delimiter.
  (when (and (< beg end) (memq (char-before beg) '(?\n ?\s ?\t)))
    (save-excursion
      (goto-char beg)
      (skip-chars-backward " \t")
      (when (and (>= (- (point) (point-min)) 3)
                 (equal (buffer-substring-no-properties (- (point) 3) (point))
                        "\\[\n"))
        (setq beg (- (point) 3)))))
  (funcall detect beg end old))

(with-eval-after-load 'org-latex-preview
  (setq org-latex-preview-preamble
        (tau--org-preview-math-header org-latex-preview-preamble))
  (advice-add 'org-latex-preview--place-from-elements :around
              #'tau--org-latex-preview-math)
  (advice-add 'org-latex-preview-mode--maybe-track-element-here :before-while
              #'tau--org-latex-preview-track-p)
  (advice-add 'org-latex-preview-mode--detect-fragments-in-change :around
              #'tau--org-latex-preview-detect)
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
