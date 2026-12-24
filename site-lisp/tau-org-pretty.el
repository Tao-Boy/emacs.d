;;; tau-org-pretty.el --- Zero-dependency Org visual polish -*- lexical-binding: t; -*-

;;; Commentary:

;; Lightweight, zero-dependency visual polish for `org-mode':
;; 1. Heading bullets (built-in `compose-region' + `font-lock-add-keywords',
;;    replacing `org-bullets' / `org-superstar' with zero external packages).
;; 2. Cross-platform system Times-style serif font ONLY for Org prose &
;;    headings (`Times New Roman' on Windows/macOS, `Liberation Serif' /
;;    `Nimbus Roman' / `DejaVu Serif' on Linux), while preserving the
;;    original monospace font for code blocks (including native font-lock
;;    syntax faces), inline code, tables, LaTeX fragments, and metadata.
;; 3. Generous centered text margins (built-in `window-margins', replacing
;;    `olivetti') and relaxed line spacing.

;;; Code:

(require 'face-remap)

(defvar tau-font-families)
(defvar tau-font-height)

(defgroup tau-org-pretty nil
  "Zero-dependency visual polish for Org buffers."
  :group 'org-appearance
  :prefix "tau-org-pretty-")

(defcustom tau-org-pretty-bullets ["◉" "○" "◆" "◇" "▸" "▹"]
  "Vector of Unicode bullets cycled by Org heading level."
  :type '(vector string))

(defcustom tau-org-pretty-serif-families
  '("Times New Roman" "Times" "Liberation Serif" "Nimbus Roman" "DejaVu Serif")
  "Platform default Times-style serif font candidates for Org prose."
  :type '(repeat string))

(defcustom tau-org-pretty-serif-height 1.12
  "Relative height multiplier for the Org Times serif font.
Compensates for the smaller x-height of Times compared to monospace/CJK fonts."
  :type 'number)

(defcustom tau-org-pretty-body-width 96
  "Target text column width (in columns) when centering Org buffers."
  :type 'integer)

(defcustom tau-org-pretty-min-margin 4
  "Minimum left/right margin (in columns) when the window is narrower."
  :type 'integer)

(defcustom tau-org-pretty-line-spacing 0.22
  "Extra vertical spacing between lines in Org buffers."
  :type '(choice (const :tag "Default" nil) number))

(defconst tau-org-pretty--fixed-faces
  '(fixed-pitch
    line-number line-number-current-line
    org-indent org-hide
    org-table org-table-header org-formula
    org-code org-verbatim
    org-block org-block-begin-line org-block-end-line
    org-meta-line org-document-info-keyword org-special-keyword
    org-drawer org-property-value org-checkbox org-date org-tag
    org-latex-and-related
    ;; Native syntax-highlighting faces inside `#+begin_src' code blocks.
    font-lock-builtin-face
    font-lock-comment-face font-lock-comment-delimiter-face
    font-lock-constant-face font-lock-doc-face
    font-lock-function-name-face font-lock-function-call-face
    font-lock-keyword-face font-lock-negation-char-face
    font-lock-number-face font-lock-operator-face
    font-lock-preprocessor-face
    font-lock-property-name-face font-lock-property-use-face
    font-lock-punctuation-face font-lock-bracket-face font-lock-delimiter-face
    font-lock-regexp-grouping-backslash font-lock-regexp-grouping-construct
    font-lock-string-face font-lock-type-face
    font-lock-variable-name-face font-lock-variable-use-face
    font-lock-warning-face)
  "Faces that keep the original monospace font inside Org buffers.")

(defvar-local tau-org-pretty--remap-cookies nil
  "Face-remap cookies installed by `tau-org-pretty-mode'.")

(defvar-local tau-org-pretty--saved-line-spacing nil
  "Previous buffer-local `line-spacing' before `tau-org-pretty-mode'.")

;;;; 1. Heading bullets

(defun tau-org-pretty--compose-heading ()
  "Compose Org heading stars at match 1 into indented Unicode bullets."
  (let* ((beg (match-beginning 1))
         (end (match-end 1))
         (level (- end beg))
         (bullet (aref tau-org-pretty-bullets
                       (mod (1- level) (length tau-org-pretty-bullets)))))
    (when (> level 1)
      (dotimes (i (1- level))
        (compose-region (+ beg i) (+ beg i 1) ?\s)))
    (compose-region (1- end) end bullet)
    nil))

(defconst tau-org-pretty--font-lock-keywords
  '(("^\\(\\*+\\) " (0 (tau-org-pretty--compose-heading))))
  "Font-lock rules composing Org heading stars into bullets.")

;;;; 2. Org-only Times serif typography (mixed-pitch)

(defun tau-org-pretty--find-font (families)
  "Return the first installed font family from FAMILIES, or nil."
  (catch 'found
    (dolist (family families)
      (when (find-font (font-spec :family family))
        (throw 'found family)))))

(defun tau-org-pretty--apply-fonts ()
  "Remap Org prose to a system Times serif font while keeping code monospace."
  (tau-org-pretty--clear-fonts)
  (when (display-graphic-p)
    (when-let* ((serif (tau-org-pretty--find-font tau-org-pretty-serif-families)))
      (let ((mono (or (and (boundp 'tau-font-families)
                           (tau-org-pretty--find-font tau-font-families))
                      (face-attribute 'default :family nil t)))
            (mono-height (or (and (boundp 'tau-font-height) tau-font-height)
                             (face-attribute 'default :height nil t))))
        (push (face-remap-add-relative
               'default :family serif :height tau-org-pretty-serif-height)
              tau-org-pretty--remap-cookies)
        (dolist (face tau-org-pretty--fixed-faces)
          (push (face-remap-add-relative
                 face :family mono :height mono-height)
                tau-org-pretty--remap-cookies))))))

(defun tau-org-pretty--clear-fonts ()
  "Remove face remappings installed by `tau-org-pretty-mode'."
  (dolist (cookie tau-org-pretty--remap-cookies)
    (face-remap-remove-relative cookie))
  (setq tau-org-pretty--remap-cookies nil))

;;;; 3. Generous centered writing margins

(defun tau-org-pretty--update-window-margins (&optional window)
  "Apply symmetric centered writing margins to WINDOW for pretty Org buffers."
  (let* ((win (or window (selected-window)))
         (buf (window-buffer win)))
    (when (and (window-live-p win)
               (buffer-local-value 'tau-org-pretty-mode buf))
      (let* ((frame (window-frame win))
             (char-w (max 1 (frame-char-width frame)))
             (fringes (window-fringes win))
             (usable-px (- (window-pixel-width win)
                           (or (nth 0 fringes) 0)
                           (or (nth 1 fringes) 0)))
             (total (/ usable-px char-w))
             (left-m (cond
                      ((< total 44) 0)
                      ((> total (+ tau-org-pretty-body-width
                                   (* 2 tau-org-pretty-min-margin)))
                       (/ (- total tau-org-pretty-body-width) 2))
                      (t tau-org-pretty-min-margin)))
             (right-m (cond
                       ((< total 44) 0)
                       ((> total (+ tau-org-pretty-body-width
                                    (* 2 tau-org-pretty-min-margin)))
                        (- total tau-org-pretty-body-width left-m))
                       (t tau-org-pretty-min-margin))))
        (with-current-buffer buf
          (setq-local left-margin-width left-m
                      right-margin-width right-m
                      fringes-outside-margins t))
        (unless (equal (window-margins win) (cons left-m right-m))
          (set-window-margins win left-m right-m))))))

(defun tau-org-pretty--update-all-windows (&optional frame)
  "Refresh Org writing margins across all windows on FRAME."
  (dolist (win (window-list frame 'no-minibuf))
    (tau-org-pretty--update-window-margins win)))

(defun tau-org-pretty--on-window-config-change ()
  "Refresh Org writing margins after any window configuration change."
  (tau-org-pretty--update-all-windows (selected-frame)))

;;;; Minor mode

;;;###autoload
(define-minor-mode tau-org-pretty-mode
  "Zero-dependency visual polish for Org buffers (bullets, Times font, margins)."
  :lighter nil
  (if tau-org-pretty-mode
      (progn
        (setq tau-org-pretty--saved-line-spacing line-spacing)
        (setq-local line-spacing tau-org-pretty-line-spacing)
        (unless (memq 'composition font-lock-extra-managed-props)
          (setq-local font-lock-extra-managed-props
                      (cons 'composition font-lock-extra-managed-props)))
        (font-lock-add-keywords nil tau-org-pretty--font-lock-keywords 'append)
        (tau-org-pretty--apply-fonts)
        (add-hook 'window-configuration-change-hook
                  #'tau-org-pretty--on-window-config-change nil t)
        (add-hook 'window-size-change-functions
                  #'tau-org-pretty--update-all-windows)
        (add-hook 'window-buffer-change-functions
                  #'tau-org-pretty--update-all-windows)
        (tau-org-pretty--update-all-windows)
        (when font-lock-mode
          (font-lock-flush)))
    (setq-local line-spacing tau-org-pretty--saved-line-spacing)
    (font-lock-remove-keywords nil tau-org-pretty--font-lock-keywords)
    (save-excursion
      (save-restriction
        (widen)
        (decompose-region (point-min) (point-max))))
    (tau-org-pretty--clear-fonts)
    (remove-hook 'window-configuration-change-hook
                 #'tau-org-pretty--on-window-config-change t)
    (setq-local left-margin-width 0
                right-margin-width 0
                fringes-outside-margins nil)
    (dolist (win (get-buffer-window-list (current-buffer) nil t))
      (set-window-margins win 0 0))
    (when font-lock-mode
      (font-lock-flush))))

(provide 'tau-org-pretty)
;;; tau-org-pretty.el ends here
