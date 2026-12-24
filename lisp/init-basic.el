;;; init-basic.el --- Better defaults -*- lexical-binding: t; -*-

;;; Commentary:

;; Built-in settings: run-time GC policy, deferred-loading hooks,
;; encoding, input method, files, windows, minibuffer, editing and
;; session state.

;;; Code:

;;;; Garbage collection

(defvar tau-gc-cons-threshold (* 64 1024 1024)
  "Value of `gc-cons-threshold' after startup.")

(defun tau--gc-defer ()
  "Give completion more space without disabling GC in long prompts."
  (setq gc-cons-threshold (max gc-cons-threshold (* 128 1024 1024))))

(defun tau--gc-restore ()
  "Restore the run-time GC threshold, unless a minibuffer is still open.
`minibuffer-exit-hook' runs while the exited minibuffer still counts
towards `minibuffer-depth', so with recursive minibuffers the threshold
stays raised until the outermost one exits."
  (when (<= (minibuffer-depth) 1)
    (setq gc-cons-threshold tau-gc-cons-threshold)))

(defun tau--gc-when-unfocused ()
  "Collect garbage when Emacs loses focus, when a pause goes unnoticed."
  (unless (frame-focus-state)
    (garbage-collect)))

;; The minibuffer hooks are installed only after startup, so that a
;; prompt shown while the init files load cannot end the startup GC
;; pause early.
(add-hook 'emacs-startup-hook
          (lambda ()
            (setq gc-cons-threshold tau-gc-cons-threshold
                  gc-cons-percentage 0.1)
            (add-hook 'minibuffer-setup-hook #'tau--gc-defer)
            (add-hook 'minibuffer-exit-hook #'tau--gc-restore)
            (add-function :after after-focus-change-function
                          #'tau--gc-when-unfocused)))

;;;; Deferred loading

(defvar tau-first-input-hook nil
  "Transient hook run once, before the first interactive command.
Global modes that are not needed to draw the first frame are enabled
here instead of during startup.")

(defun tau--run-first-input-hook ()
  "Run and clear `tau-first-input-hook'."
  (remove-hook 'pre-command-hook #'tau--run-first-input-hook)
  (run-hooks 'tau-first-input-hook)
  (setq tau-first-input-hook nil))

(add-hook 'pre-command-hook #'tau--run-first-input-hook -100)

;;;; Startup

(setq initial-scratch-message nil
      ;; `lisp-interaction-mode' would run `prog-mode-hook' (and load
      ;; line numbers, electric pairs, ...) for *scratch* during startup.
      initial-major-mode 'fundamental-mode)

;;;; Performance

(setq-default bidi-paragraph-direction 'left-to-right
              cursor-in-non-selected-windows nil)

(setq bidi-inhibit-bpa t
      highlight-nonselected-windows nil
      fast-but-imprecise-scrolling t
      redisplay-skip-fontification-on-input t
      read-process-output-max (* 1024 1024)  ; LSP servers send large replies.
      process-adaptive-read-buffering nil
      ffap-machine-p-known 'reject           ; Don't ping hostnames at point.
      auto-mode-case-fold nil)

;; Eliminate the default 50ms pipe-read stall on Windows for subprocesses
;; such as `dvisvgm', `rg' and LSP servers.
(defvar w32-pipe-read-delay)
(defvar w32-pipe-buffer-size)
(when sys/win32p
  (setq w32-pipe-read-delay 0
        w32-pipe-buffer-size (* 64 1024)))

;;;; Encoding

(set-language-environment "UTF-8")
(prefer-coding-system 'utf-8-unix)
(set-default-coding-systems 'utf-8-unix)

;;;; Input method (built-in Quail)

;; Lazily registered Tiger code (虎码); `site-lisp/chinese-tiger.el' only
;; loads on the first `C-\' (`toggle-input-method').
(setq default-input-method "chinese-tiger")
(register-input-method
 "chinese-tiger" "Chinese-GB" #'quail-use-package
 "虎" "虎码输入法（纯 Quail，码表来源：lvyww/tiger-code）"
 "chinese-tiger")

;;;; Files

(setq make-backup-files nil
      auto-save-default nil
      create-lockfiles nil
      require-final-newline t
      vc-follow-symlinks t
      delete-by-moving-to-trash t)

;; Revert buffers whose files changed on disk.
(use-package autorevert
  :hook (tau-first-input . global-auto-revert-mode)
  :custom
  (auto-revert-avoid-polling t)             ; Use file notifications.
  (auto-revert-check-vc-info nil)
  (global-auto-revert-non-file-buffers t)
  (auto-revert-verbose nil))

;; Disable expensive modes in buffers with very long lines.
(use-package so-long
  :hook (tau-first-input . global-so-long-mode))

;; Built-in EditorConfig support (Emacs 30+).
(use-package editorconfig
  :hook (tau-first-input . editorconfig-mode))

;;;; Windows

;; Emacs 31: smarter automatic window splitting and cleaner buffer killing.
(setq split-window-preferred-direction 'longest
      kill-buffer-quit-windows t
      help-window-select t)

;; Undo/redo window layouts with `C-c <left>' and `C-c <right>'.
(use-package winner
  :hook (tau-first-input . winner-mode))

;;;; Interaction

(setq use-short-answers t
      y-or-n-p-use-read-key t
      use-dialog-box nil
      ring-bell-function #'ignore
      enable-recursive-minibuffers t
      ;; Hide commands that don't apply to the current mode from M-x.
      read-extended-command-predicate #'command-completion-default-include-p
      ;; Keep the cursor out of the minibuffer prompt.
      minibuffer-prompt-properties '(read-only t cursor-intangible t
                                     face minibuffer-prompt)
      isearch-lazy-count t)

(add-hook 'minibuffer-setup-hook #'cursor-intangible-mode)

;;;; Editing

(setq-default indent-tabs-mode nil
              tab-width 4)

(setq kill-do-not-save-duplicates t
      save-interprogram-paste-before-kill t
      set-mark-command-repeat-pop t
      sentence-end-double-space nil)

;;;; Spell checking (built-in Flyspell + Hunspell)

(declare-function flyspell-overlay-p "flyspell" (o))
(declare-function flyspell-accept-buffer-local-defs "flyspell" (&optional force))
(declare-function flyspell-correct-word "flyspell" (event))
(declare-function flyspell-do-correct "flyspell"
                  (replace poss word cursor-location start end save))
(declare-function ispell--run-on-word "ispell" (word))

(defun tau--hunspell-dict-arg ()
  "Return the explicit path to bundled `hunspell/en_US' (no extension) if present.
Passing the full path directly to `hunspell -d' avoids Windows MinGW
`DICPATH' colon-splitting bugs on drive letters like `C:\\...'."
  (let ((local-aff (expand-file-name "hunspell/en_US.aff" user-emacs-directory)))
    (if (and (file-readable-p local-aff)
             (file-readable-p (file-name-with-extension local-aff "dic")))
        (convert-standard-filename (file-name-sans-extension local-aff))
      "en_US")))

(defun tau--hunspell-setup-env ()
  "Configure UTF-8 and dictionary paths for Hunspell on Windows."
  (when sys/win32p
    (unless (getenv "LANG")
      (setenv "LANG" "en_US.UTF-8"))))

(use-package ispell
  :defer t
  :custom
  (ispell-program-name "hunspell")
  (ispell-dictionary "en_US")
  (ispell-local-dictionary "en_US")
  (ispell-personal-dictionary (locate-user-emacs-file ".cache/hunspell_en_US"))
  (ispell-silently-savep t)
  :config
  (make-directory (locate-user-emacs-file ".cache") t)
  (tau--hunspell-setup-env)
  (let* ((local-aff (expand-file-name "hunspell/en_US.aff" user-emacs-directory))
         (dict-arg (tau--hunspell-dict-arg)))
    ;; Restrict word characters to ASCII letters so Chinese text in Org/comments
    ;; is skipped instead of being sent to the English dictionary.
    (setq ispell-local-dictionary-alist
          `(("en_US" "[A-Za-z]" "[^A-Za-z]" "[']" nil ("-d" ,dict-arg) nil utf-8)))
    (when (boundp 'ispell-hunspell-dictionary-alist)
      (setq ispell-hunspell-dictionary-alist ispell-local-dictionary-alist))
    (when (and (file-name-absolute-p dict-arg)
               (boundp 'ispell-hunspell-dict-paths-alist))
      (setq ispell-hunspell-dict-paths-alist
            `(("en_US" ,(convert-standard-filename local-aff)))))))

(defun tau--flyspell-eligible-p ()
  "Return non-nil if the current buffer should auto-enable Flyspell.
Skips internal/temp buffers, read-only files, and files inside `elpa/' so
`package-upgrade' and byte-compilation never stall on `hunspell'."
  (and (not noninteractive)
       buffer-file-name
       (not buffer-read-only)
       (not (string-prefix-p " " (buffer-name)))
       (not (file-remote-p buffer-file-name))
       (not (file-in-directory-p buffer-file-name package-user-dir))
       (executable-find "hunspell")))

(defun tau--maybe-flyspell-mode ()
  "Enable `flyspell-mode' in editable user text buffers when `hunspell' exists."
  (when (tau--flyspell-eligible-p)
    (tau--hunspell-setup-env)
    (flyspell-mode 1)))

(defun tau--maybe-flyspell-prog-mode ()
  "Check spelling in code comments and strings when Hunspell exists."
  (when (tau--flyspell-eligible-p)
    (tau--hunspell-setup-env)
    (flyspell-prog-mode)))

(defvar-local tau--flyspell-suggest-cache nil
  "Recent suggestions returned by Flyspell in this buffer.")

(defvar ispell-filter)

(defun tau--flyspell-cache-suggestions (beg end result)
  "Keep suggestions for BEG..END from Flyspell's RESULT without another query."
  (when (and (consp result) (nth 2 result))
    (unless tau--flyspell-suggest-cache
      (setq tau--flyspell-suggest-cache (make-hash-table :test #'equal)))
    (when (>= (hash-table-count tau--flyspell-suggest-cache) 128)
      (clrhash tau--flyspell-suggest-cache))
    (puthash (buffer-substring-no-properties beg end)
             (delete-dups (copy-sequence (nth 2 result)))
             tau--flyspell-suggest-cache))
  ;; A non-nil hook result would suppress the misspelling overlay.
  nil)

(defvar tau--flyspell-suggest-timer nil
  "Idle timer showing spelling suggestions when point rests on a misspelling.")

(defun tau--flyspell-overlay-at-point ()
  "Return the Flyspell overlay at or immediately before point, or nil."
  (or (seq-find #'flyspell-overlay-p (overlays-at (point)))
      (and (> (point) (point-min))
           (seq-find #'flyspell-overlay-p (overlays-at (1- (point)))))))

(defun tau--flyspell-suggestions (word &optional cached-only)
  "Return corrections for WORD.  Never start or wait for Ispell if CACHED-ONLY."
  (or (and tau--flyspell-suggest-cache
           (gethash word tau--flyspell-suggest-cache))
      ;; Whole-buffer checks may flag a word without providing suggestions.
      ;; Only an explicit correction command may make a follow-up request.
      (unless cached-only
        (with-timeout (2 (ispell-kill-ispell t)
                         (user-error "拼写检查超时，请重试"))
          (flyspell-accept-buffer-local-defs t)
          (let* ((ispell-filter nil)
                 (result (ispell--run-on-word word)))
            (when (consp result)
              (delete-dups (nth 2 result))))))))

(defun tau--flyspell-echo-suggestions ()
  "Display existing spelling suggestions on idle without doing process I/O."
  (when (and (bound-and-true-p flyspell-mode)
             tau--flyspell-suggest-cache
             (not (active-minibuffer-window))
             (not isearch-mode)
             (not (current-message)))
    (when-let* ((ov (tau--flyspell-overlay-at-point))
                (word (buffer-substring-no-properties
                       (overlay-start ov) (overlay-end ov)))
                (cands (tau--flyspell-suggestions word t)))
      (let ((message-log-max nil))
        (message "拼写建议 [%s]: %s  (C-; 选词 / C-. 替换)"
                 word (mapconcat #'identity (seq-take cands 6) " · "))))))

(defun tau-flyspell-correct ()
  "Correct the misspelled word at point using `completing-read'."
  (interactive)
  (if-let* ((ov (tau--flyspell-overlay-at-point)))
      (let* ((beg (overlay-start ov))
             (end (overlay-end ov))
             (word (buffer-substring-no-properties beg end))
             (cands (tau--flyspell-suggestions word))
             (save-opt "[加入个人词典]")
             (ignore-opt "[本次忽略]")
             (choice (completing-read
                      (format "修正 [%s]: " word)
                      (append cands (list save-opt ignore-opt))
                      nil nil)))
        (unless (string-empty-p choice)
          (unless (and (overlay-buffer ov)
                       (equal beg (overlay-start ov)) (equal end (overlay-end ov))
                       (equal word (buffer-substring-no-properties beg end)))
            (user-error "待修正的单词已改变"))
          (let ((action (cond ((equal choice save-opt) 'save)
                              ((equal choice ignore-opt) 'session)
                              (t choice))))
            (when (symbolp action)
              (flyspell-accept-buffer-local-defs t))
            (flyspell-do-correct action (list word) word beg beg end (point))
            (when tau--flyspell-suggest-cache
              (remhash word tau--flyspell-suggest-cache))
            (when (eq action 'save)
              (message "已将 \"%s\" 加入个人词典" word)))))
    (call-interactively #'ispell-word)))

(defun tau-flyspell-quick-replace ()
  "Replace the misspelled word at point with the top suggestion cleanly.
Avoids built-in `flyspell-auto-correct-word' printing a circular,
repeated `Corrections:' list across the echo area."
  (interactive)
  (if-let* ((ov (tau--flyspell-overlay-at-point))
            (beg (overlay-start ov))
            (end (overlay-end ov))
            (word (buffer-substring-no-properties beg end))
            (top (car (tau--flyspell-suggestions word))))
      (progn
        (flyspell-do-correct top (list word) word beg beg end (point))
        (let ((message-log-max nil))
          (message "已替换: %s → %s" word top)))
    (tau-flyspell-correct)))

(use-package flyspell
  :defer t
  :hook ((text-mode . tau--maybe-flyspell-mode)
         (prog-mode . tau--maybe-flyspell-prog-mode))
  :custom
  (flyspell-issue-message-flag nil)
  (flyspell-issue-welcome-flag nil)
  :config
  (add-hook 'flyspell-incorrect-hook #'tau--flyspell-cache-suggestions)
  (keymap-set flyspell-mode-map "C-;" #'tau-flyspell-correct)
  (keymap-set flyspell-mode-map "M-$" #'tau-flyspell-correct)
  (keymap-set flyspell-mode-map "C-." #'tau-flyspell-quick-replace)
  ;; Right-click misspelled words for suggestions on Windows/GUI.
  (keymap-set flyspell-mouse-map "<mouse-3>" #'flyspell-correct-word)
  (unless tau--flyspell-suggest-timer
    (setq tau--flyspell-suggest-timer
          (run-with-idle-timer 0.35 t #'tau--flyspell-echo-suggestions))))

;;;; Session state

(use-package savehist
  :hook (tau-first-input . savehist-mode)
  :custom
  (history-length 1000)
  (history-delete-duplicates t)
  (savehist-additional-variables '(search-ring regexp-search-ring)))

(use-package recentf
  :hook (tau-first-input . recentf-mode)
  :custom
  (recentf-max-saved-items 300)
  (recentf-auto-cleanup 'never)            ; Don't stat every entry on start.
  (recentf-autosave-interval 300)          ; Emacs 31.
  (recentf-show-messages nil)              ; Emacs 31.
  (recentf-exclude `(,(regexp-quote (locate-user-emacs-file "elpa/"))
                     ,(regexp-quote (locate-user-emacs-file "org-persist/"))
                     ,(regexp-quote (locate-user-emacs-file "eln-cache/"))
                     ,(regexp-quote (locate-user-emacs-file ".cache/"))
                     "/tmp/" "\\`/[^/]+:" "COMMIT_EDITMSG\\'")))

;; Cheap at startup (the places file is read lazily), and it has to be
;; active before the first file is visited.
(use-package saveplace
  :demand t
  :custom (save-place-autosave-interval 300) ; Emacs 31.
  :config (save-place-mode 1))

(provide 'init-basic)
;;; init-basic.el ends here
