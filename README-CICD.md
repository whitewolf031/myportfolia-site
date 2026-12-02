# myportfolia-site — CI/CD (v2)

Fayllar (repo ildiziga, mavjudlarini almashtiring):
    .github/workflows/ci.yml           (testlar + image build/push GHCR + Telegram)
    .github/workflows/cd.yml           (faqat serverga deploy + Telegram)
    .github/script/notify-telegram.sh
    docker-compose.yml                 (3 xizmatga `image:` qo'shilgan, `build:` qolgan)

Oqim: main ga push -> CI (testlar -> build-push -> Telegram) -> CI OK bo'lsa CD (serverga deploy -> Telegram).
CI yiqilsa: Telegram'ni CI yuboradi (CD ishga tushmaydi). PR da faqat testlar, xabar yo'q.

Secrets (Environment `production`): SERVER_HOST, SERVER_USER, SERVER_SSH_KEY, SERVER_APP_DIR, [SERVER_PORT],
GHCR_USER, GHCR_TOKEN (read:packages), TELEGRAM_BOT_TOKEN, TELEGRAM_CHAT_ID (shaxsiy chat), APP_ENV_FILE.
Variables ishlatilmaydi. TELEGRAM_THREAD_ID kerak emas.
