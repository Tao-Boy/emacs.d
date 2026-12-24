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

(defvar-local tau-org-pretty--saved-layout nil
  "Layout and composition settings saved when enabling the mode.")

;;;; 1. Heading bullets

(defun tau-org-pretty--compose-heading ()
  "Compose Org heading stars at match 1 into indented Unicode bullets."
  (let* ((beg (match-beginning 1))
         (end (match-end 1))
         (level (- end beg))
         (count (length tau-org-pretty-bullets)))
    (when (> count 0)
      (dotimes (i (1- level))
        (compose-region (+ beg i) (+ beg i 1) ?\s))
      (compose-region (1- end) end
                      (aref tau-org-pretty-bullets (mod (1- level) count))))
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

(defun tau-org-pretty--update-window-margins (win)
  "Center prose in WIN independently of other windows showing this buffer."
  (when (and (window-live-p win) (eq (window-buffer win) (current-buffer)))
    (let* ((current (window-margins win))
           ;; Body width excludes scroll bars and fringes.  Add back only
           ;; our margins so a second redisplay computes the same result.
           (total (+ (window-body-width win)
                     (or (car current) 0) (or (cdr current) 0)))
           (space (if (< total 44) 0
                    (max (* 2 tau-org-pretty-min-margin)
                         (- total tau-org-pretty-body-width))))
           (left (and (> space 0) (/ space 2)))
           (right (and left (- space left))))
      (unless (equal current (cons left right))
        (set-window-margins win left right)))))

;;;; Minor mode

;;;###autoload
(define-minor-mode tau-org-pretty-mode
  "Show heading bullets, serif prose and centered margins in Org."
  :lighter nil
  (cond
   ((and tau-org-pretty-mode (not tau-org-pretty--saved-layout))
    (setq tau-org-pretty--saved-layout
          (list line-spacing fringes-outside-margins
                (memq 'composition font-lock-extra-managed-props)))
    (setq-local line-spacing tau-org-pretty-line-spacing
                fringes-outside-margins t)
    (unless (memq 'composition font-lock-extra-managed-props)
      (setq-local font-lock-extra-managed-props
                  (cons 'composition font-lock-extra-managed-props)))
    (font-lock-add-keywords nil tau-org-pretty--font-lock-keywords 'append)
    (tau-org-pretty--apply-fonts)
    ;; A local size hook also runs when a window starts showing this buffer.
    (add-hook 'window-size-change-functions
              #'tau-org-pretty--update-window-margins nil t)
    (mapc #'tau-org-pretty--update-window-margins
          (get-buffer-window-list (current-buffer) nil t)))
   ((and (not tau-org-pretty-mode) tau-org-pretty--saved-layout)
    (remove-hook 'window-size-change-functions
                 #'tau-org-pretty--update-window-margins t)
    (setq-local line-spacing (nth 0 tau-org-pretty--saved-layout)
                fringes-outside-margins (nth 1 tau-org-pretty--saved-layout))
    (unless (nth 2 tau-org-pretty--saved-layout)
      (setq-local font-lock-extra-managed-props
                  (remq 'composition font-lock-extra-managed-props)))
    (setq tau-org-pretty--saved-layout nil)
    (font-lock-remove-keywords nil tau-org-pretty--font-lock-keywords)
    ;; Do not decompose unrelated text (e.g. mathematical symbols).
    (with-silent-modifications
      (save-excursion
        (save-restriction
          (widen)
          (goto-char (point-min))
          (while (re-search-forward "^\\*+ " nil t)
            (decompose-region (match-beginning 0) (1- (match-end 0)))))))
    (tau-org-pretty--clear-fonts)
    (dolist (win (get-buffer-window-list (current-buffer) nil t))
      (set-window-margins win left-margin-width right-margin-width))))
  (when font-lock-mode (font-lock-flush)))

(provide 'tau-org-pretty)
;;; tau-org-pretty.el ends here
