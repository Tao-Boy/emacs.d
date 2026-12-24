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

(defvar tau-math-aas-mode)
(declare-function texmathp "ext:texmathp" ())
(declare-function org-element-context "org-element" (&optional element))
(declare-function org-at-heading-p "org" (&optional invisible-not-ok))
(declare-function org-at-table-p "org-table" (&optional table-type))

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

(defconst tau-math-aas--tex-delimiter
  (rx (or "$$" "$" "\\(" "\\)" "\\[" "\\]"
          (seq "\\" (or "begin" "end") "{"
               (or "math" "displaymath" "equation" "align" "alignat"
                   "gather" "multline" "flalign" "eqnarray")
               (? "*") "}")))
  "Math delimiters recognized in built-in LaTeX mode.")

(defun tau-math-aas--tex-math-p ()
  "Use AUCTeX when available, otherwise scan the current TeX paragraph."
  (if (fboundp 'texmathp)
      (texmathp)
    (save-match-data
      (save-excursion
        (let ((end (point)) delimiter)
          ;; TeX disallows paragraph breaks in math.  Bound work on large
          ;; generated files that have no blank lines.
          (let ((limit (max (point-min) (- end 8192))))
            (unless (re-search-backward "^[ \t]*$" limit t)
              (goto-char limit)))
          (while (re-search-forward tau-math-aas--tex-delimiter end t)
            (let* ((token (match-string-no-properties 0))
                   (state (save-excursion (syntax-ppss (match-beginning 0)))))
              (unless (or (nth 3 state) (nth 4 state) (nth 5 state))
                (setq delimiter
                      (cond ((member token '("$" "$$"))
                             (unless (equal token delimiter) token))
                            ((or (member token '("\\(" "\\["))
                                 (string-prefix-p "\\begin" token))
                             token))))))
          delimiter)))))

(defun tau-math-aas--empty-display-p ()
  "Recognize the empty line created by `dm' before Org can parse it."
  (and (bolp) (looking-at-p (rx "\n" (* blank) "\\]"))
       (>= (- (point) (point-min)) 3)
       (equal (buffer-substring-no-properties (- (point) 3) (point)) "\\[\n")))

(defun tau-math-aas--context ()
  "Return `math', `text' or nil when expansion is inappropriate."
  (if (derived-mode-p 'org-mode)
      (let* ((elem (org-element-context))
             (type (org-element-type elem)))
        (cond
         ((and (eq type 'paragraph) (tau-math-aas--empty-display-p)) 'math)
         ((and (memq type '(latex-fragment latex-environment))
               (< (org-element-property :begin elem) (point)
                  (- (org-element-property :end elem)
                     (or (org-element-property :post-blank elem) 0)))
               (or (eq type 'latex-environment)
                   (string-match-p (rx bos (or "\\(" "\\[" "$"))
                                   (org-element-property :value elem))))
          'math)
         ((or (memq type '(src-block inline-src-block example-block export-block
                           code verbatim link keyword node-property comment
                           comment-block fixed-width))
              (org-at-heading-p) (org-at-table-p))
          nil)
         (t 'text)))
    (let ((state (syntax-ppss)))
      (unless (or (nth 3 state) (nth 4 state))
        (if (or (tau-math-aas--empty-display-p) (tau-math-aas--tex-math-p))
            'math
          'text)))))

(defun tau-math-aas--in-math-p ()
  "Return non-nil when point is inside a math expression."
  (eq (tau-math-aas--context) 'math))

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
       (and prev (or (tau-math-aas--ascii-letter-p prev)
                     (<= ?0 prev ?9)
                     (memq prev '(?\) ?\] ?\} ?|))))))))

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
  "Expand complete triggers only.  Ordinary typing never invokes the parser."
  (when (and tau-math-aas-mode (not isearch-mode) (characterp last-command-event))
    (let ((end (point)) context)
      (cl-dolist (rule (gethash last-command-event tau-math-aas--index))
        (let* ((key (aref rule 0))
               (scope (aref rule 2))
               (beg (- end (length key))))
          (when (and (>= beg (point-min))
                     (string= (buffer-substring-no-properties beg end) key)
                     (tau-math-aas--boundary-ok-p beg key scope)
                     (eq (if (eq scope 'text) 'text 'math)
                         (or context (setq context (or (tau-math-aas--context)
                                                       'blocked)))))
            (tau-math-aas--expand beg end (aref rule 1))
            (cl-return)))))))

(defun tau-math-aas--tab-target ()
  "Find the next placeholder or closing delimiter in the current formula."
  (when (tau-math-aas--in-math-p)
    (save-excursion
      (save-match-data
        (let* ((start (point))
               (eol (line-end-position))
               (close (when (re-search-forward (rx (or "\\)" "\\]" "$$" "$")) eol t)
                        (point))))
          (goto-char start)
          (cond
           ((search-forward "{}" (or close eol) t) (1- (point)))
           ((search-forward "}" (or close eol) t) (point))
           (close)
           ;; The display snippet puts its closing delimiter on the next line.
           ((progn (goto-char eol) (looking-at "\n[ \t]*\\\\]"))
            (match-end 0))))))))

(defun tau-math-aas-tab ()
  "Jump within this formula, returning non-nil only when point moved."
  (interactive)
  (when-let* ((target (and tau-math-aas-mode (tau-math-aas--tab-target))))
    (goto-char target)
    t))

(defvar-keymap tau-math-aas-mode-map
  :doc "Leave Org cycling and the major mode's TAB binding intact."
  "TAB" '(menu-item "" tau-math-aas-tab
          :filter (lambda (cmd)
                    (and (not (derived-mode-p 'org-mode))
                         (tau-math-aas--tab-target)
                         cmd))))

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
        (when (derived-mode-p 'org-mode)
          (add-hook 'org-cycle-tab-first-hook #'tau-math-aas-tab nil t)))
    (remove-hook 'post-self-insert-hook #'tau-math-aas--post-self-insert t)
    (when (derived-mode-p 'org-mode)
      (remove-hook 'org-cycle-tab-first-hook #'tau-math-aas-tab t))))

(provide 'tau-math-aas)
;;; tau-math-aas.el ends here
