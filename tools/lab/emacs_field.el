;; Khung soạn của Emacs (bản NS), cho IME Lab: emacs -Q -l emacs_field.el, biến môi trường GTV_OUT là <file>.
;; Ghi nội dung ra <file> mỗi khi đổi; <file>.ready khi đã nhận phím; có <file>.clear thì xoá hết.
;; Emacs đưa từng ký tự của chuỗi bộ gõ chèn vào như phím gõ (nsterm.m, `insertText:`): ký tự xoá là phím ⌫. Nó tự xử lý ⌫, mũi tên, phím có ⌃ ⌥, không đưa cho bộ gõ.
(setq inhibit-startup-screen t make-backup-files nil auto-save-default nil ring-bell-function 'ignore)
(defvar gtv-out (getenv "GTV_OUT"))
(let ((coding-system-for-write 'utf-8-unix))
  (switch-to-buffer (get-buffer-create "gtv"))
  (text-mode)
  (when (fboundp 'electric-indent-local-mode) (electric-indent-local-mode -1)))
(defun gtv-save (&rest _)
  (with-current-buffer "gtv"
    (let ((coding-system-for-write 'utf-8-unix) (inhibit-message t))
      (write-region (point-min) (point-max) gtv-out nil 'silent))))
(with-current-buffer "gtv" (add-hook 'after-change-functions #'gtv-save nil t))
(run-with-timer 0.2 0.03 (lambda ()
  (when (file-exists-p (concat gtv-out ".clear"))
    (with-current-buffer "gtv" (erase-buffer))
    (gtv-save)
    (delete-file (concat gtv-out ".clear")))))
(run-with-timer 1.0 nil (lambda ()
  (select-frame-set-input-focus (selected-frame))
  (gtv-save)
  (run-with-timer 1.2 nil (lambda () (write-region "ready" nil (concat gtv-out ".ready") nil 'silent)))))
