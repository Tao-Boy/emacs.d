;;; tau-dict.el --- Zero-dependency offline English-Chinese dictionary -*- lexical-binding: t; -*-

;;; Commentary:

;; Offline English-Chinese bilingual dictionary powered by Emacs 29+'s
;; built-in SQLite engine (`sqlite-open' / `sqlite-select') and the
;; curated open-source ECDICT database (`dict/ecdict.db', MIT license).
;;
;; - 0 ms startup cost (database opens lazily on first lookup).
;; - Sub-millisecond offline lookup with IPA phonetics, Chinese and
;;   English definitions, exam tags, and automatic lemma resolution.
;; - `C-c y' (`tau-dict-lookup'): non-intrusive echo-area preview
;;   (use `C-u C-c y' for the full bilingual detail buffer).
;; - `C-c Y' (`tau-dict-search'): prompt for any word and open the
;;   full `*Tau-Dict*' detail buffer (`q' to close, `s' to search again).

;;; Code:

(require 'subr-x)

(defgroup tau-dict nil
  "Zero-dependency offline English-Chinese dictionary."
  :group 'applications
  :prefix "tau-dict-")

(defcustom tau-dict-db-file (locate-user-emacs-file "dict/ecdict.db")
  "Path to the offline ECDICT SQLite database."
  :type 'file)

(defvar tau-dict--db nil
  "Cached read-only SQLite handle for `tau-dict-db-file'.")

(defvar tau-dict--db-path nil
  "Absolute path of the database currently open in `tau-dict--db'.")

(defconst tau-dict--tag-names
  '(("zk" . "中考")
    ("gk" . "高考")
    ("cet4" . "CET-4")
    ("cet6" . "CET-6")
    ("ky" . "考研")
    ("toefl" . "TOEFL")
    ("ielts" . "IELTS")
    ("gre" . "GRE"))
  "Human-readable labels for ECDICT exam tags.")

(defconst tau-dict--exchange-names
  '(("p" . "过去式")
    ("d" . "过去分词")
    ("i" . "现在分词")
    ("3" . "第三人称单数")
    ("r" . "比较级")
    ("t" . "最高级")
    ("s" . "复数")
    ("0" . "原型"))
  "Human-readable labels for ECDICT morphological inflection codes.")

(defun tau-dict--ensure-db ()
  "Return an open read-only SQLite handle, opening it lazily on first use."
  (unless (and (fboundp 'sqlite-available-p) (sqlite-available-p))
    (user-error "当前 Emacs 未启用内置 SQLite 支持"))
  (let ((path (expand-file-name tau-dict-db-file)))
    (unless (and tau-dict--db (equal path tau-dict--db-path))
      (unless (file-readable-p path)
        (user-error "未找到离线词库文件: %s" path))
      (tau-dict--close-db)
      (setq tau-dict--db (sqlite-open path 'readonly)
            tau-dict--db-path path)))
  tau-dict--db)

(defun tau-dict--close-db ()
  "Close the cached SQLite handle cleanly on Emacs exit."
  (when (and tau-dict--db (sqlitep tau-dict--db))
    (ignore-errors (sqlite-close tau-dict--db))
    (setq tau-dict--db nil tau-dict--db-path nil)))

(add-hook 'kill-emacs-hook #'tau-dict--close-db)

(defun tau-dict--select-word (db word)
  "Query exact WORD (case-insensitive) from DB."
  (car (sqlite-select
        db
        "SELECT word, phonetic, translation, definition, tag, exchange \
FROM dict WHERE word = ? LIMIT 1"
        (list word))))

(defun tau-dict--select-lemma (db word)
  "Return the base lemma for WORD from the `lemma' table in DB, or nil."
  (caar (sqlite-select
         db
         "SELECT base FROM lemma WHERE form = ? LIMIT 1"
         (list word))))

(defun tau-dict--fallback-stems (word)
  "Generate simple English stem candidates for WORD as a last resort."
  (let ((w (downcase word))
        cands)
    (when (string-suffix-p "'s" w)
      (push (substring w 0 -2) cands))
    (when (and (> (length w) 4) (string-suffix-p "ies" w))
      (push (concat (substring w 0 -3) "y") cands))
    (when (and (> (length w) 4) (string-suffix-p "ing" w))
      (push (substring w 0 -3) cands)
      (push (concat (substring w 0 -3) "e") cands))
    (when (and (> (length w) 3) (string-suffix-p "ed" w))
      (push (substring w 0 -2) cands)
      (push (substring w 0 -1) cands))
    (when (and (> (length w) 3) (string-suffix-p "es" w))
      (push (substring w 0 -2) cands))
    (when (and (> (length w) 2) (string-suffix-p "s" w))
      (push (substring w 0 -1) cands))
    (nreverse cands)))

(defun tau-dict--query (raw-word)
  "Look up RAW-WORD in ECDICT, resolving lemmas when helpful.
Returns a plist (:entry ROW :lemma-entry ROW-OR-NIL), or nil if not found."
  (let* ((word (string-trim (string-replace "’" "'" raw-word)
                            "[^A-Za-z0-9]+" "[^A-Za-z0-9]+"))
         (db (unless (string-empty-p word) (tau-dict--ensure-db)))
         (entry (and db (tau-dict--select-word db word)))
         (lemma-name (and db (tau-dict--select-lemma db word)))
         (lemma-entry (and lemma-name
                           (not (and entry (string-equal-ignore-case
                                            (nth 0 entry) lemma-name)))
                           (tau-dict--select-word db lemma-name))))
    (cond
     (entry
      (list :entry entry :lemma-entry lemma-entry))
     (lemma-entry
      (list :entry lemma-entry :lemma-entry nil))
     (t
      (let (found)
        (dolist (stem (tau-dict--fallback-stems word))
          (unless found
            (setq found (tau-dict--select-word db stem))))
        (when found
          (list :entry found :lemma-entry nil)))))))

(defun tau-dict--format-tags (tag-str)
  "Format space-separated ECDICT TAG-STR into readable labels."
  (when (and tag-str (not (string-empty-p tag-str)))
    (mapconcat (lambda (tok)
                 (or (cdr (assoc tok tau-dict--tag-names)) (upcase tok)))
               (split-string tag-str nil t)
               " · ")))

(defun tau-dict--format-exchange (exch-str)
  "Format ECDICT EXCH-STR into readable inflection pairs."
  (when (and exch-str (not (string-empty-p exch-str)))
    (let (parts)
      (dolist (item (split-string exch-str "/" t))
        (when-let* ((pos (string-search ":" item))
                    (code (substring item 0 pos))
                    (val (substring item (1+ pos)))
                    (label (cdr (assoc code tau-dict--exchange-names))))
          (push (format "%s: %s" label val) parts)))
      (when parts
        (mapconcat #'identity (nreverse parts) "   ")))))

(defun tau-dict--echo-summary (result)
  "Display a concise one-line dictionary summary for RESULT in the echo area."
  (let* ((entry (plist-get result :entry))
         (lemma (plist-get result :lemma-entry))
         (word (nth 0 entry))
         (phonetic (nth 1 entry))
         (trans (nth 2 entry))
         (tags (tau-dict--format-tags (nth 4 entry)))
         (one-line (replace-regexp-in-string "[ \t]*\n+[ \t]*" "；" (string-trim trans)))
         (extra (when (and lemma (string-empty-p (or phonetic "")))
                  (let ((l-ph (nth 1 lemma))
                        (l-tr (replace-regexp-in-string
                               "[ \t]*\n+[ \t]*" "；"
                               (string-trim (nth 2 lemma)))))
                    (format "  ← 原型 %s%s %s"
                            (nth 0 lemma)
                            (if (string-empty-p (or l-ph "")) "" (format " /%s/" l-ph))
                            l-tr))))
         (message-log-max nil))
    (message "%s%s  %s%s%s"
             (propertize word 'face 'bold)
             (if (string-empty-p (or phonetic ""))
                 ""
               (propertize (format " /%s/" phonetic) 'face 'font-lock-keyword-face))
             one-line
             (if extra extra "")
             (if tags (propertize (format "  [%s]" tags) 'face 'shadow) ""))))

(defvar-keymap tau-dict-mode-map
  :doc "Keymap for `*Tau-Dict*' detail buffers."
  :parent special-mode-map
  "s" #'tau-dict-search
  "y" #'tau-dict-lookup)

(define-derived-mode tau-dict-mode special-mode "Tau-Dict"
  "Major mode for viewing offline ECDICT bilingual entries."
  (setq-local truncate-lines nil
              word-wrap t))

(defun tau-dict--insert-entry (entry)
  "Insert formatted bilingual ENTRY at point."
  (let ((word (nth 0 entry))
        (phonetic (nth 1 entry))
        (trans (nth 2 entry))
        (defn (nth 3 entry))
        (tags (tau-dict--format-tags (nth 4 entry)))
        (exch (tau-dict--format-exchange (nth 5 entry))))
    (insert (propertize word 'face '(:weight bold :height 1.25)))
    (unless (string-empty-p (or phonetic ""))
      (insert "  " (propertize (format "/%s/" phonetic) 'face 'font-lock-keyword-face)))
    (when tags
      (insert "  " (propertize (format "[%s]" tags) 'face 'shadow)))
    (insert "\n\n")
    (when (and trans (not (string-empty-p trans)))
      (insert (propertize "中文释义\n" 'face 'font-lock-function-name-face))
      (dolist (line (split-string (string-trim trans) "\n" t))
        (insert "  " (string-trim line) "\n"))
      (insert "\n"))
    (when (and defn (not (string-empty-p defn)))
      (insert (propertize "English Definition\n" 'face 'font-lock-type-face))
      (dolist (line (split-string (string-trim defn) "\n" t))
        (insert "  " (string-trim line) "\n"))
      (insert "\n"))
    (when exch
      (insert (propertize "词形变化\n" 'face 'shadow))
      (insert "  " exch "\n\n"))))

(defun tau-dict--show-detail (result)
  "Render full bilingual RESULT in a read-only `*Tau-Dict*' popup buffer."
  (let ((buf (get-buffer-create "*Tau-Dict*"))
        (entry (plist-get result :entry))
        (lemma (plist-get result :lemma-entry)))
    (with-current-buffer buf
      (let ((inhibit-read-only t))
        (erase-buffer)
        (tau-dict-mode)
        (tau-dict--insert-entry entry)
        (when lemma
          (insert (propertize "── 原型词条 ──\n\n" 'face 'shadow))
          (tau-dict--insert-entry lemma))
        (insert (propertize "[s] 查其他词   [q] 关闭" 'face 'shadow))
        (goto-char (point-min))))
    (display-buffer
     buf
     '((display-buffer-reuse-window display-buffer-at-bottom)
       (window-height . fit-window-to-buffer)
       (dedicated . t)))
    (when-let* ((win (get-buffer-window buf)))
      (select-window win))))

(defun tau-dict--target-word (&optional prompt-p)
  "Return the target English word from region, point, or minibuffer prompt."
  (let ((default (cond
                  ((use-region-p)
                   (string-trim (buffer-substring-no-properties
                                 (region-beginning) (region-end))))
                  ((save-excursion
                     (skip-chars-backward "A-Za-z0-9'’-")
                     (let ((start (point)))
                       (skip-chars-forward "A-Za-z0-9'’-")
                       (when (< start (point))
                         (buffer-substring-no-properties start (point)))))))))
    (if (or prompt-p (not default) (string-empty-p default))
        (read-string (if (and default (not (string-empty-p default)))
                         (format "查词 (默认 %s): " default)
                       "查词: ")
                     nil nil default)
      default)))

;;;###autoload
(defun tau-dict-lookup (&optional detail)
  "Look up the English word at point in the offline ECDICT database.
Displays a concise one-line summary in the echo area; with prefix
argument DETAIL (`C-u'), opens the full bilingual `*Tau-Dict*' buffer."
  (interactive "P")
  (let* ((word (tau-dict--target-word nil))
         (result (tau-dict--query word)))
    (if (not result)
        (message "未查到词条: %s" word)
      (if detail
          (tau-dict--show-detail result)
        (tau-dict--echo-summary result)))))

;;;###autoload
(defun tau-dict-search (&optional word)
  "Prompt for WORD (defaulting to word at point) and show full bilingual detail."
  (interactive)
  (let* ((target (or word (tau-dict--target-word t)))
         (result (tau-dict--query target)))
    (if (not result)
        (message "未查到词条: %s" target)
      (tau-dict--show-detail result))))

(provide 'tau-dict)
;;; tau-dict.el ends here
