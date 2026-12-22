#!/data/data/com.termux/files/usr/bin/bash
# mirror_build.sh — الدورة الموحدة الوحيدة: تحديث، رفع، والفحص في CI
set -e
REPO=Mirorr_scorpion_v5
cd ~/$REPO
git pull --rebase
git add -A
git commit -m "fix: step ${1:-update} — $(date +%F_%H%M)" || echo "لا تغييرات"
git push origin main
echo "=== راقب Actions ثم تابع فقط بعد ✅ ==="
echo "https://github.com/magdymeko456-cell/$REPO/actions"
