;;; tau-math-aas.el --- Zero-dependency auto-activating LaTeX math snippets -*- lexical-binding: t; -*-

;;; Commentary:

;; Lightweight, zero-dependency replacement for `cdlatex' inspired by
;; `aas.el' / `laas.el'.  Expands math snippets automatically via
;; `post-self-insert-hook' in `org-mode', `latex-mode', and `LaTeX-mode',
;; with:
;; - Text-mode triggers (`mk', `dm') that work anywhere on a line
;;   (including right after Chinese characters), outside src blocks/tables.
;; - Math-mode triggers (Greek `;a' / `;t', operators `ff', `sum', `sin',
;;   etc.) and postfix triggers (`sr', `cb', `jk', `kj') guarded against
;;   expanding inside `\commands'.
;; - Clean `undo-boundary' before every expansion so `C-/' reverts the
;;   expansion back to the raw typed characters.
;; - Built-in `TAB' jump inside math to hop into the next empty `{}' or
;;   past closing delimiters (`}', `\)', `\]', `$') with no snippet engine.

;;; Code:

(require 'cl-lib)

(defgroup tau-math-aas nil
  "Zero-dependency auto-activating LaTeX math snippets."
  :group 'tex
  :prefix "tau-math-aas-")

(defcustom tau-math-aas-text-snippets
  '(("mk" . "\\(?\\)")
    ("dm" . "\\[\n?\n\\]"))
  "Alist of (KEY . TEMPLATE) auto-expanded outside math mode.
A `?' in TEMPLATE marks the final cursor position."
  :type '(alist :key-type string :value-type string))

(defcustom tau-math-aas-math-snippets
  '(;; Greek letters & symbols (`;' prefix, matching prior CDLaTeX bindings)
    (";a" . "\\alpha")
    (";b" . "\\beta")
    (";g" . "\\gamma")
    (";G" . "\\Gamma")
    (";d" . "\\delta")
    (";D" . "\\Delta")
    (";e" . "\\epsilon")
    (";z" . "\\zeta")
    (";h" . "\\eta")
    (";t" . "\\theta")
    (";T" . "\\Theta")
    (";i" . "\\iota")
    (";k" . "\\kappa")
    (";l" . "\\lambda")
    (";L" . "\\Lambda")
    (";m" . "\\mu")
    (";n" . "\\nu")
    (";x" . "\\xi")
    (";X" . "\\Xi")
    (";p" . "\\pi")
    (";P" . "\\Pi")
    (";r" . "\\rho")
    (";s" . "\\sigma")
    (";S" . "\\Sigma")
    (";u" . "\\tau")
    (";f" . "\\phi")
    (";F" . "\\Phi")
    (";c" . "\\chi")
    (";y" . "\\psi")
    (";Y" . "\\Psi")
    (";w" . "\\omega")
    (";W" . "\\Omega")
    (";<" . "\\leq")
    (";>" . "\\geq")
    (";!" . "\\neq")
    (";+" . "\\pm")
    (";-" . "\\mp")
    ;; Structures & operators
    ("ff" . "\\frac{?}{}")
    ("sum" . "\\sum_{?}^{n} ")
    ("prod" . "\\prod_{?}^{n} ")
    ("int" . "\\int_{?}^{b} \\, dx")
    ("lim" . "\\lim_{? \\to \\infty} ")
    ("xx" . "\\times")
    ("inn" . "\\in")
    ("nin" . "\\notin")
    ("AA" . "\\forall")
    ("EE" . "\\exists")
    ("oo" . "\\infty")
    ("pd" . "\\partial")
    ("nbl" . "\\nabla")
    ("sin" . "\\sin")
    ("cos" . "\\cos")
    ("tan" . "\\tan")
    ("log" . "\\log")
    ("ln" . "\\ln")
    ("exp" . "\\exp"))
  "Alist of (KEY . TEMPLATE) auto-expanded inside math mode.
Keys starting with a letter only expand at a word boundary and never
immediately after `\\'."
  :type '(alist :key-type string :value-type string))

(defcustom tau-math-aas-postfix-snippets
  '(("sr" . "^{2}")
    ("cb" . "^{3}")
    ("jk" . "_{?}")
    ("kj" . "^{?}"))
  "Alist of (KEY . TEMPLATE) auto-expanded inside math after variables/brackets.
Works after variables, brackets, and symbols such as `\\alpha'."
  :type '(alist :key-type string :value-type string))

(defvar tau-math-aas--index nil
  "Hash table mapping last character of a key to candidate rules.
Each rule is a vector [KEY TEMPLATE SCOPE], where SCOPE is `text',
`math', or `postfix', sorted by KEY length descending.")

(defun tau-math-aas-rebuild-index ()
  "Rebuild the fast last-character lookup index from snippet alists."
  (let ((tbl (make-hash-table :test 'eq)))
    (dolist (spec `((text . ,tau-math-aas-text-snippets)
                    (math . ,tau-math-aas-math-snippets)
                    (postfix . ,tau-math-aas-postfix-snippets)))
      (let ((scope (car spec)))
        (dolist (pair (cdr spec))
          (let* ((key (car pair))
                 (tmpl (cdr pair))
                 (last-ch (aref key (1- (length key)))))
            (push (vector key tmpl scope) (gethash last-ch tbl))))))
    (maphash
     (lambda (ch rules)
       (puthash ch
                (sort rules (lambda (a b) (> (length (aref a 0)) (length (aref b 0)))))
                tbl))
     tbl)
    (setq tau-math-aas--index tbl)))

(defun tau-math-aas--in-math-p ()
  "Return non-nil if point is strictly inside a LaTeX math fragment or environment."
  (cond
   ((derived-mode-p 'org-mode)
    (when (fboundp 'org-element-context)
      (let ((elem (org-element-context)))
        (when (memq (org-element-type elem) '(latex-fragment latex-environment))
          (let* ((beg (org-element-property :begin elem))
                 (raw-end (- (org-element-property :end elem)
                             (or (org-element-property :post-blank elem) 0)))
                 (end (save-excursion
                        (goto-char raw-end)
                        (skip-chars-backward "\n\r")
                        (point))))
            (and beg (> (point) beg) (< (point) end)))))))
   ((fboundp 'texmathp)
    (texmathp))
   (t nil)))

(defun tau-math-aas--org-plain-text-p ()
  "Return non-nil if point is in normal Org text (not heading/table/src)."
  (if (derived-mode-p 'org-mode)
      (and (not (org-at-heading-p))
           (not (org-at-table-p))
           (not (org-in-src-block-p)))
    (not (nth 4 (syntax-ppss)))))

(defun tau-math-aas--ascii-letter-p (ch)
  "Return non-nil if CH is an ASCII letter."
  (and ch (or (<= ?a ch ?z) (<= ?A ch ?Z))))

(defun tau-math-aas--boundary-ok-p (beg key scope)
  "Return non-nil if KEY starting at BEG satisfies boundary rules for SCOPE."
  (let ((prev (char-before beg))
        (first-letter (tau-math-aas--ascii-letter-p (aref key 0))))
    (pcase scope
      ('text
       (or (null prev)
           (memq prev '(?\s ?\t ?\n))
           (> prev 127)))
      ('math
       (if first-letter
           (and (not (eq prev ?\\))
                (not (tau-math-aas--ascii-letter-p prev)))
         (not (eq prev ?\\))))
      ('postfix
       ;; Allow right after variables, brackets, or LaTeX symbols like `\alpha',
       ;; blocking only an immediate leading backslash (`\sr').
       (not (eq prev ?\\))))))

(defun tau-math-aas--expand (beg end template)
  "Replace region BEG..END with TEMPLATE, placing point at `?' if present."
  (undo-boundary)
  (delete-region beg end)
  (let ((qpos (string-search "?" template)))
    (if qpos
        (let ((before (substring template 0 qpos))
              (after (substring template (1+ qpos))))
          (insert before)
          (let ((target (point)))
            (insert after)
            (goto-char target)))
      (insert template))))

(defun tau-math-aas--post-self-insert ()
  "Auto-expand matching math or text snippet after `self-insert-command'."
  (when (and tau-math-aas-mode
             (not isearch-mode)
             (characterp last-command-event))
    (unless tau-math-aas--index
      (tau-math-aas-rebuild-index))
    (when-let* ((rules (gethash last-command-event tau-math-aas--index)))
      (let* ((end (point))
             (in-math (tau-math-aas--in-math-p))
             (plain-text (and (not in-math) (tau-math-aas--org-plain-text-p))))
        (cl-dolist (rule rules)
          (let* ((key (aref rule 0))
                 (tmpl (aref rule 1))
                 (scope (aref rule 2))
                 (len (length key))
                 (beg (- end len)))
            (when (and (>= beg (point-min))
                       (if (eq scope 'text) plain-text in-math)
                       (string= (buffer-substring-no-properties beg end) key)
                       (tau-math-aas--boundary-ok-p beg key scope))
              (tau-math-aas--expand beg end tmpl)
              (cl-return))))))))

(defun tau-math-aas-tab ()
  "Jump to the next empty `{}' or past the next closing math delimiter.
Returns non-nil if point moved, nil otherwise."
  (interactive)
  (when (and tau-math-aas-mode (tau-math-aas--in-math-p))
    (let ((eol (line-end-position)))
      (cond
       ;; Jump into the next empty brace pair `{}` on the current line.
       ((save-excursion
          (when (search-forward "{}" eol t)
            (1- (point))))
        (search-forward "{}" eol t)
        (backward-char 1)
        t)
       ;; Otherwise jump past the next closing math/brace delimiter.
       ((re-search-forward "\\\\)\\|\\\\]\\|[}$]" eol t)
        t)))))

(defun tau-math-aas--latex-tab ()
  "Run `tau-math-aas-tab' inside math, else fall back to standard indentation."
  (interactive)
  (unless (tau-math-aas-tab)
    (indent-for-tab-command)))

(defvar-keymap tau-math-aas-mode-map
  :doc "Keymap for `tau-math-aas-mode'.")

;;;###autoload
(define-minor-mode tau-math-aas-mode
  "Zero-dependency auto-activating LaTeX math snippets."
  :lighter " AAS"
  :keymap tau-math-aas-mode-map
  (if tau-math-aas-mode
      (progn
        (unless tau-math-aas--index
          (tau-math-aas-rebuild-index))
        (add-hook 'post-self-insert-hook #'tau-math-aas--post-self-insert nil t)
        (if (derived-mode-p 'org-mode)
            (add-hook 'org-tab-first-hook #'tau-math-aas-tab nil t)
          (keymap-local-set "TAB" #'tau-math-aas--latex-tab)))
    (remove-hook 'post-self-insert-hook #'tau-math-aas--post-self-insert t)
    (when (derived-mode-p 'org-mode)
      (remove-hook 'org-tab-first-hook #'tau-math-aas-tab t))))

(provide 'tau-math-aas)
;;; tau-math-aas.el ends here
