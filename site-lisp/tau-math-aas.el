;;; tau-math-aas.el --- Zero-dependency auto-activating LaTeX math snippets -*- lexical-binding: t; -*-

;;; Commentary:

;; Lightweight, zero-dependency replacement for `cdlatex' inspired by
;; `aas.el' / `laas.el'.  Expands math snippets automatically via
;; `post-self-insert-hook' in `org-mode', `latex-mode', and `LaTeX-mode',
;; with:
;; - `C-c m' for inline math and `C-c d' for display math, even with a
;;   Chinese input method active.
;; - Literal TeX templates from nvim-config/snippets/tex/tex.lua alongside
;;   the original bindings.  Use a fixed form for common choices.  No Lua
;;   runtime, capture transforms or linked fields are needed.
;; - Text, line-start and math triggers respect Org's protected contexts.
;;   Symbols can follow variables, and superscripts can follow commands.
;; - Separate undo steps for each automatic expansion.
;; - Built-in `TAB' jump inside math to hop into the next empty `{}' or
;;   past closing delimiters (`}', `\)', `\]') with no snippet engine.

;;; Code:

(require 'cl-lib)

(defvar tau-math-aas-mode)
(declare-function org-element-context "org-element" (&optional element))
(declare-function org-at-heading-p "org" (&optional invisible-not-ok))
(declare-function org-at-table-p "org-table" (&optional table-type))

(defgroup tau-math-aas nil
  "Zero-dependency auto-activating LaTeX math snippets."
  :group 'tex
  :prefix "tau-math-aas-")

(defcustom tau-math-aas-text-snippets
  '(("bal" . "\\begin{align*}\n  ?\n\\end{align*}"))
  "Alist of (KEY . TEMPLATE) auto-expanded outside math mode.
A `?' in TEMPLATE marks the cursor position.  In math, TAB advances
to the next empty brace pair."
  :type '(alist :key-type string :value-type string))

(defcustom tau-math-aas-line-snippets
  '(("ben" . "\\begin{enumerate}[(a)]\n  \\item ?\n\\end{enumerate}")
    ("bit" . "\\begin{itemize}\n  \\item ?\n\\end{itemize}")
    ("im" . "\\item ")
    ("bcr" . "\\begin{center}\n  ?\n\\end{center}")
    ("cha" . "\\chapter{?}")
    ("par" . "\\paragraph{?}")
    ("sec" . "\\section{?}")
    ("ssec" . "\\subsection{?}"))
  "Text templates restricted to the first non-blank position on a line.
The item shortcut also requires a LaTeX list."
  :type '(alist :key-type string :value-type string))

(defcustom tau-math-aas-shared-snippets
  '(("tit" . "\\textit{?}")
    ("ttt" . "\\texttt{?}")
    ("tbf" . "\\textbf{?}")
    ("eph" . "\\emph{?}"))
  "Font commands usable in both text and math."
  :type '(alist :key-type string :value-type string))

(defcustom tau-math-aas-math-snippets
  '(;; Greek letters, symbols and operators from the original bindings.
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
    ;; Structures and operators.
    ("ff" . "\\frac{?}{}")
    ("sum" . "\\sum_{?}^{n} ")
    ("prod" . "\\prod_{?}^{n} ")
    ("int" . "\\int_{?}^{b} \\, dx")
    ("lim" . "\\lim_{? \\to \\infty} ")
    ("nin" . "\\notin")
    ("AA" . "\\forall")
    ("EE" . "\\exists")
    ("pd" . "\\partial")
    ("nbl" . "\\nabla")
    ("sin" . "\\sin")
    ("cos" . "\\cos")
    ("tan" . "\\tan")
    ("log" . "\\log")
    ("ln" . "\\ln")
    ("exp" . "\\exp")
    ;; Relations, logic and symbols.
    ("..." . "\\dots")
    ("\\cdot." . "\\cdots")
    ("\\vdot." . "\\vdots")
    ("!=" . "\\neq")
    ("==" . "&=")
    ("~=" . "\\approx")
    ("~~" . "\\sim")
    (">=" . "\\geq")
    ("<=" . "\\leq")
    ("\\leq=" . "&\\leq")
    ("\\geq=" . "&\\geq")
    (">>" . "\\gg")
    ("<<" . "\\ll")
    ("=>" . "\\implies")
    ("aa" . "\\forall")
    ("ee" . "\\exists")
    ("land" . "\\land")
    ("lor" . "\\lor")
    ("\\\\\\" . "\\setminus")
    ("emp" . "\\emptyset")
    ("+-" . "\\pm")
    ("-+" . "\\mp")
    ("<>" . "\\diamond")
    ("ell" . "\\ell")
    ("nabla" . "\\nabla")
    ("neg" . "\\neg")
    ("po" . "\\propto")
    ("##" . "\\#")
    ("ii" . "\\int")
    ("oii" . "\\oint")
    (";A" . "\\Alpha")
    (";B" . "\\Beta")
    (";Z" . "\\Zeta")
    ("\\pii" . "p_i")
    ;; Fonts and common sets.
    ("msf" . "\\mathsf{?}")
    ("bm" . "\\bm{?}")
    ("bf" . "\\mathbf{?}")
    ("cal" . "\\mathcal{?}")
    ("scr" . "\\mathscr{?}")
    ("mbb" . "\\mathbb{?}")
    ("mrm" . "\\mathrm{?}")
    ("PP" . "\\mathcal{P}")
    ("SS" . "\\mathcal{S}")
    ("LL" . "\\mathcal{L}")
    ("FF" . "\\mathscr{F}")
    ("IS" . "\\mathcal{IS}")
    ;; Functions and blackboard bold.
    ("asin" . "\\arcsin")
    ("acos" . "\\arccos")
    ("atan" . "\\arctan")
    ("cot" . "\\cot")
    ("acot" . "\\arccot")
    ("csc" . "\\csc")
    ("acsc" . "\\arccsc")
    ("sec" . "\\sec")
    ("asec" . "\\arcsec")
    ("grad" . "\\grad")
    ("curl" . "\\curl")
    ("div" . "\\div")
    ("lap" . "\\laplacian")
    ("bbr" . "\\mathbb{R}")
    ("bbq" . "\\mathbb{Q}")
    ("bbh" . "\\mathbb{H}")
    ("bbc" . "\\mathbb{C}")
    ("bbz" . "\\mathbb{Z}")
    ("bbn" . "\\mathbb{N}")
    ("bb1" . "\\mathbbm{1}")
    ("bbe" . "\\mathbb{E}")
    ;; Accents and operators.
    ("cv" . "\\conv")
    ("bar" . "\\bar{?}")
    ("ob" . "\\overbrace{?}^{}")
    ("td" . "\\tilde{?}")
    ("dot" . "\\dot{?}")
    ("doo" . "\\ddot{?}")
    ("hat" . "\\hat{?}")
    ("vec" . "\\vec{?}")
    ("ring" . "\\mathring{?}")
    ("ub" . "\\underbrace{?}")
    ("vb" . "\\vb{?}")
    ("vu" . "\\vu{?}")
    ("kk" . "\\operatorname{ker}")
    ("deg" . "\\operatorname{deg}")
    ("spp" . "\\operatorname{supp}")
    ("imm" . "\\operatorname{im}")
    ("tr" . "\\tr")
    ("span" . "\\operatorname{span}")
    ("aut" . "\\Aut")
    ("gal" . "\\Gal")
    ("rank" . "\\rank")
    ("dim" . "\\operatorname{dim}")
    ("det" . "\\operatorname{det}")
    ("vol" . "\\Vol")
    ("->" . "\\xlongrightarrow{?}")
    ("<-" . "\\xlongleftarrow{?}")
    ;; After a variable the postfix binding takes precedence.
    ("--" . "\\longleftrightarrow")
    ("min" . "\\min")
    ("max" . "\\max")
    ("sup" . "\\sup")
    ("inf" . "\\inf")
    ("//" . "\\frac{?}{}")
    ("dd" . "\\d ")
    ("sch" . "\\Sch")
    ("bv" . "\\bigg\\vert")
    ("\\psii" . "\\psi_i")
    ("\\varphii" . "\\varphi_i")
    ("\\psi~" . "\\tilde{\\psi}")
    ("\\varphi~;" . "\\tilde{\\varphi}")
    ("ang" . "\\angle ")
    ("ed" . "\\ed")
    ;; Cases, matrices and bra-ket notation.
    ("case" . "\\begin{cases}\n  ?\n\\end{cases}")
    ("bmat" . "\\begin{bmatrix}\n  ?\n\\end{bmatrix}")
    ("Bmat" . "\\begin{Bmatrix}\n  ?\n\\end{Bmatrix}")
    ("pmat" . "\\begin{pmatrix}\n  ?\n\\end{pmatrix}")
    ("Vmat" . "\\begin{Vmatrix}\n  ?\n\\end{Vmatrix}")
    ("II3" .
     "\\begin{bmatrix}\n  1 & & \\\\\n  & 1 & \\\\\n  & & 1 \\\\\n\\end{bmatrix}")
    ("II4" .
     "\\begin{bmatrix}\n  1 & & & \\\\\n  & 1 & & \\\\\n  & & 1 & \\\\\n  & & & 1 \\\\\n\\end{bmatrix}")
    ("II5" .
     "\\begin{bmatrix}\n  1 & & & &\\\\\n  & 1 & & &\\\\\n  & & 1 & &\\\\\n  & & & 1 &\\\\\n  & & & & 1\\\\\n\\end{bmatrix}")
    ("II6" .
     "\\begin{bmatrix}\n  1 & & & & &\\\\\n  & 1 & & & &\\\\\n  & & 1 & & &\\\\\n  & & & 1 & &\\\\\n  & & & & 1 &\\\\\n  & & & & & 1\\\\\n\\end{bmatrix}")
    ("pv" . "\\pdv{?}{}")
    ("bk" . "\\braket{?}{}")
    ("kb" . "\\dyad{?}{}")
    ;; Use empty groups for the remaining TAB stops.
    ("2int" . "\\int_{?}^{}\\int_{}^{} {} \\, d{}\\, d{}"))
  "Alist of (KEY . TEMPLATE) auto-expanded inside math mode.
Keys starting with a letter only expand at a word boundary and never
immediately after `\\'."
  :type '(alist :key-type string :value-type string))

(defcustom tau-math-aas-infix-snippets
  '(;; Products, relations, arrows and sets.
    ("c." . "\\cdot")
    ("o." . "\\odot")
    ("v." . "\\vdot")
    ("xx" . "\\times")
    ("inn" . "\\in")
    ("oo" . "\\infty")
    ("eqv" . "\\equiv")
    ("iff" . "\\iff")
    ("notin" . "\\notin")
    ("to" . "\\to")
    ("mto" . "\\mapsto")
    ("get" . "\\gets")
    ("up" . "\\uparrow")
    ("down" . "\\downarrow")
    ("mid" . "\\mid")
    ("cap" . "\\cap")
    ("cup" . "\\cup")
    ("sub" . "\\subset")
    ("cir" . "\\circ")
    ("ot" . "\\otimes")
    ("op" . "\\oplus")
    ("perp" . "\\perp")
    ("hbar" . "\\hbar")
    ("ns" . "\\unlhd")
    ("not" . "\\not")
    ("par" . "\\partial")
    ("lhs" . "\\mathrm{L.H.S}")
    ("rhs" . "\\mathrm{R.H.S}")
    ("b|" . "\\Big|_{?}")
    ;; Greek letters.
    ("eps" . "\\epsilon")
    ("vps" . "\\varepsilon")
    ("Eps" . "\\Epsilon")
    ("eta" . "\\eta")
    ("Eta" . "\\Eta")
    ("iot" . "\\iota")
    ("Iot" . "\\Iota")
    ("kap" . "\\kappa")
    ("Kap" . "\\Kappa")
    ("lam" . "\\lambda")
    ("Lam" . "\\Lambda")
    ("mu" . "\\mu")
    ("Mu" . "\\Mu")
    ("nu" . "\\nu")
    ("Nu" . "\\Nu")
    ("pi" . "\\pi")
    ("Pi" . "\\Pi")
    ("rho" . "\\rho")
    ("Rho" . "\\Rho")
    ("sig" . "\\sigma")
    ("Sig" . "\\Sigma")
    ("tau" . "\\tau")
    ("Tau" . "\\Tau")
    ("ups" . "\\ups")
    ("Ups" . "\\Ups")
    ("phi" . "\\phi")
    ("Phi" . "\\Phi")
    ("vhi" . "\\varphi")
    ("Vhi" . "\\Varphi")
    ("chi" . "\\chi")
    ("Chi" . "\\Chi")
    ("psi" . "\\psi")
    ("Psi" . "\\Psi")
    ("ome" . "\\omega")
    ("Ome" . "\\Omega")
    ;; Modular arithmetic, physics and delimiters.
    ("mod" . "\\mod{?}")
    ("bmod" . "\\bmod{?}")
    ("nmod" . "\\nmod{?}")
    ("pmod" . "\\pmod{?}")
    ("SI" . "\\SI{?}{}")
    ("sq" . "\\sqrt{?}")
    ("cond" . "\\cond(?)")
    ("cqty" . "\\complexqty{?}{}")
    ("pr" . "\\Pr")
    ("bra" . "\\bra{?}")
    ("ket" . "\\ket{?}")
    ("lrs" . "{\\left( ? \\right)}")
    ("lrb" . "{\\left\\{ ? \\right\\}}")
    ("lrm" . "{\\left[ ? \\right]}")
    ("vab" . "\\|?\\|")
    ("lr<" . "\\left\\langle ? \\right\\rangle")
    ;; Limits and integrals.
    ("lsup" . "\\limsup_{?}")
    ("linf" . "\\liminf_{?}")
    ("bot" . "\\bigotimes_{?}^{}")
    ("bcap" . "\\bigcap_{?}^{}")
    ("bcup" . "\\bigcup_{?}^{}")
    ("oint" . "\\oint_{?}^{} {} \\, d{}")
    ("iint" . "\\iint_{-\\infty}^{\\infty} {?} \\, d{}")
    ("lint" . "\\int_{\\infty} {?} \\, d{}"))
  "Math shortcuts allowed next to a variable, but not inside a command."
  :type '(alist :key-type string :value-type string))

(defcustom tau-math-aas-postfix-snippets
  '(("sr" . "^{2}")
    ("cb" . "^{3}")
    ("jk" . "_{?}")
    ("kj" . "^{?}")
    ("inv" . "^{-1}")
    ("**" . "^*")
    ("tp" . "^\\top")
    ("dr" . "^\\dagger")
    ("cc" . "^c")
    ("++" . "^+")
    ("--" . "^-"))
  "Math shortcuts applied after variables, numbers, brackets or commands."
  :type '(alist :key-type string :value-type string))

(defvar tau-math-aas--index nil
  "Map the final character to rules [KEY TEMPLATE SCOPE], longest first.")

(defvar tau-math-aas--extensions nil
  "Map each proper math key prefix to the longer snippet pairs.")

(defvar-local tau-math-aas--pending nil
  "Short expansion that can still be extended, as (BEG LEFT RIGHT KEY).")

(defun tau-math-aas-rebuild-index ()
  "Rebuild the fast last-character lookup index from snippet alists."
  (let ((tbl (make-hash-table :test 'eq))
        (extensions (make-hash-table :test 'equal)))
    (dolist (spec `((text . ,tau-math-aas-text-snippets)
                    (line . ,tau-math-aas-line-snippets)
                    (shared . ,tau-math-aas-shared-snippets)
                    (math . ,tau-math-aas-math-snippets)
                    (infix . ,tau-math-aas-infix-snippets)
                    ;; Pushed last so a postfix like -- wins after a base.
                    (postfix . ,tau-math-aas-postfix-snippets)))
      (let ((scope (car spec)))
        (dolist (pair (cdr spec))
          (let* ((key (car pair))
                 (last-ch (aref key (1- (length key)))))
            (when (memq scope '(math infix))
              (cl-loop for n from 1 below (length key)
                       do (push pair (gethash (substring key 0 n) extensions))))
            (push (vector key (cdr pair) scope) (gethash last-ch tbl))))))
    (maphash
     (lambda (ch rules)
       (puthash ch
                (sort rules (lambda (a b) (> (length (aref a 0)) (length (aref b 0)))))
                tbl))
     tbl)
    (setq tau-math-aas--index tbl
          tau-math-aas--extensions extensions)))

(defun tau-math-aas-org-fragment-p (element)
  "Return non-nil for an Org ELEMENT delimited by \\(...\\) or \\[...\\]."
  (and (eq (org-element-type element) 'latex-fragment)
       (string-match-p (rx bos (or "\\(" "\\["))
                       (org-element-property :value element))))

(defun tau-math-aas--tex-math-p ()
  "Check the current TeX paragraph for an unclosed \\( or \\[."
  (save-match-data
    (save-excursion
      (let* ((end (point)) (limit (max (point-min) (- end 8192))) math)
        (unless (re-search-backward "^[ \t]*$" limit t)
          (goto-char limit))
        (while (re-search-forward (rx "\\" (any "()[]")) end t)
          (let ((state (save-excursion (syntax-ppss (match-beginning 0)))))
            (unless (or (nth 3 state) (nth 4 state) (nth 5 state))
              (setq math (memq (char-before) '(?\( ?\[))))))
        math))))

(defun tau-math-aas--empty-display-p ()
  "Recognize the empty line in a new display before Org can parse it."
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
         ((and (tau-math-aas-org-fragment-p elem)
               (< (org-element-property :begin elem) (point)
                  (- (org-element-property :end elem)
                     (or (org-element-property :post-blank elem) 0))))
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

(defun tau-math-aas--list-item-p ()
  "Check for an open itemize or enumerate before a line-start item key."
  (save-match-data
    (save-excursion
      (let ((case-fold-search nil)
            (depth 0))
        ;; Skip closed lists, including nested ones, on the way back.
        (while (and (>= depth 0)
                    (re-search-backward
                     (rx bol (* blank) "\\" (group (or "begin" "end"))
                         "{" (or "enumerate" "itemize") "}") nil t))
          (cl-incf depth (if (equal (match-string-no-properties 1) "end") 1 -1)))
        (< depth 0)))))

(defun tau-math-aas--in-name-p (beg)
  "Check if BEG is in the name argument of \\begin, \\end or \\operatorname."
  (save-excursion
    (save-match-data
      (goto-char beg)
      (skip-chars-backward "A-Za-z")
      (and (eq (char-before) ?{)
           (looking-back (rx "\\" (or "begin" "end" "operatorname") "{")
                         (max (point-min) (- (point) 14)))))))

(defun tau-math-aas--in-command-p (beg)
  "Return non-nil if BEG is in a TeX command name."
  (save-excursion
    (goto-char beg)
    (skip-chars-backward "A-Za-z")
    (eq (char-before) ?\\)))

(defun tau-math-aas--boundary-ok-p (beg key scope)
  "Return non-nil if KEY starting at BEG satisfies boundary rules for SCOPE."
  (let ((prev (char-before beg))
        (first-letter (tau-math-aas--ascii-letter-p (aref key 0))))
    (pcase scope
      ('text
       (or (null prev)
           (memq prev '(?\s ?\t ?\n))
           (> prev 127)))
      ('line
       (save-excursion
         (goto-char beg)
         (skip-chars-backward " \t")
         (bolp)))
      ((or 'shared 'math)
       (and (not (eq prev ?\\))
            (not (and first-letter (tau-math-aas--ascii-letter-p prev)))))
      ('infix (not (tau-math-aas--in-command-p beg)))
      ('postfix
       (and prev (or (tau-math-aas--ascii-letter-p prev)
                     (<= ?0 prev ?9)
                     (memq prev '(?\) ?\] ?\} ?|)))
            ;; In particular, don't rewrite the cc in \arccos.
            (not (and (equal key "cc") (tau-math-aas--in-command-p beg))))))))

(defun tau-math-aas--scope-p (scope key context)
  "Return non-nil when SCOPE permits KEY in CONTEXT."
  (pcase scope
    ('shared (memq context '(math text)))
    ('text (eq context 'text))
    ('line (and (eq context 'text)
                (or (not (equal key "im")) (tau-math-aas--list-item-p))))
    (_ (eq context 'math))))

(defun tau-math-aas--expand (beg end template &optional key)
  "Replace BEG..END with TEMPLATE and remember an extendable math KEY."
  (undo-boundary)
  (delete-region beg end)
  (let* ((qpos (string-search "?" template))
         (left (if qpos (substring template 0 qpos) template))
         (right (if qpos (substring template (1+ qpos)) "")))
    (insert left)
    (save-excursion
      (insert right)
      ;; Give the empty display its math face before the next key,
      ;; even when redisplay skips fontification during fast input.
      (when (and font-lock-mode (derived-mode-p 'org-mode)
                 (string-prefix-p "\\[" left))
        (font-lock-ensure beg (point))))
    (when (and key (gethash key tau-math-aas--extensions))
      (setq tau-math-aas--pending (list beg left right key)))))

(defun tau-math-aas--insert-math (template)
  "Insert TEMPLATE at point in ordinary text, independently of the input method."
  (unless (eq (tau-math-aas--context) 'text)
    (user-error "Insert a formula in plain text outside an existing formula"))
  (setq tau-math-aas--pending nil)
  (tau-math-aas--expand (point) (point) template))

(defun tau-math-aas-insert-inline ()
  "Insert \\(...\\) and place point between the delimiters."
  (interactive "*")
  (tau-math-aas--insert-math "\\(?\\)"))

(defun tau-math-aas-insert-display ()
  "Insert \\[...\\] and place point on a blank line inside it."
  (interactive "*")
  (tau-math-aas--insert-math "\\[\n?\n\\]"))

(defun tau-math-aas--extend ()
  "Continue a shorter auto-expansion, e.g. bm -> bmat or ii -> iint.
Only replace the original text if typing continued at its placeholder."
  (pcase-let* ((`(,beg ,left ,right ,key) tau-math-aas--pending)
               (pos (1- (point)))
               (end (+ (point) (length right))))
    (setq tau-math-aas--pending nil)
    (when (and (<= (point-min) beg) (= pos (+ beg (length left)))
               (<= end (point-max))
               (equal left (buffer-substring-no-properties beg pos))
               (equal right (buffer-substring-no-properties (point) end)))
      (let* ((ch (char-to-string (char-before)))
             (next (concat key ch))
             (rule (assoc next (gethash key tau-math-aas--extensions))))
        (cond
         (rule (tau-math-aas--expand beg end (cdr rule) next) t)
         ((gethash next tau-math-aas--extensions)
          (setq tau-math-aas--pending (list beg (concat left ch) right next))))))))

(defun tau-math-aas--post-self-insert ()
  "Expand complete triggers only.  Ordinary typing never invokes the parser."
  (when (and tau-math-aas-mode (not isearch-mode) (characterp last-command-event)
             (not (and tau-math-aas--pending (tau-math-aas--extend))))
    (let ((end (point)) context)
      (cl-dolist (rule (gethash last-command-event tau-math-aas--index))
        (let* ((key (aref rule 0))
               (scope (aref rule 2))
               (beg (- end (length key))))
          (when (and (>= beg (point-min))
                     (string= (buffer-substring-no-properties beg end) key)
                     (tau-math-aas--boundary-ok-p beg key scope)
                     (not (tau-math-aas--in-name-p beg))
                     (tau-math-aas--scope-p
                      scope key (or context (setq context (or (tau-math-aas--context)
                                                              'blocked)))))
            (tau-math-aas--expand beg end (aref rule 1)
                                  (and (eq context 'math) key))
            (cl-return)))))))

(defun tau-math-aas--tab-target ()
  "Find the next placeholder or closing delimiter in the current formula."
  (when (tau-math-aas--in-math-p)
    (save-excursion
      (save-match-data
        (let* ((start (point))
               (eol (line-end-position))
               (close (when (re-search-forward (rx (or "\\)" "\\]")) eol t)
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
  :doc "Insert formulas locally and leave TAB to the major mode outside math."
  "C-c m" #'tau-math-aas-insert-inline
  "C-c d" #'tau-math-aas-insert-display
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
    (setq tau-math-aas--pending nil)
    (remove-hook 'post-self-insert-hook #'tau-math-aas--post-self-insert t)
    (when (derived-mode-p 'org-mode)
      (remove-hook 'org-cycle-tab-first-hook #'tau-math-aas-tab t))))

(provide 'tau-math-aas)
;;; tau-math-aas.el ends here
