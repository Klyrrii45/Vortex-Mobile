# Vortex Mobile

Клиенты Vortex Chat для Android 8+ и iPhone с iOS 16+. Приложения открывают https://95.170.96.49/ через Android WebView и WKWebView. Чаты, профиль и регистрация работают через действующий сервер. Войти можно с тем же аккаунтом. Сессия на телефоне сохраняется отдельно от браузера.

Нужны интернет и действительный сертификат HTTPS на сервере. Интерфейс мессенджера обновляется с сайта. В приложениях есть выбор фото, запрос доступа к микрофону для голосовых сообщений и экран повторного подключения. Фоновые push-уведомления пока не реализованы.

## Установка

- Android. В разделе Releases выбери подписанный файл `Vortex-Android.apk`, открой его на телефоне и подтверди установку. Для обновлений используй APK с той же подписью.
- iPhone. Скачай `Vortex-iOS-unsigned.ipa` после успешной сборки. Файл требует подписи. На Windows установи [AltServer и AltStore Classic по инструкции](https://faq.altstore.io/altstore-classic/how-to-install-altstore-windows). Сохрани IPA в «Файлы» на iPhone. В AltStore открой My Apps, нажми «+» и выбери IPA. При бесплатной подписи обновляй её в AltStore до истечения [семи дней](https://developer.apple.com/support/compare-memberships/). Для этого нужен работающий AltServer на компьютере. Не передавай данные Apple Account через GitHub.
- Для регистрации без приглашения выбери «Регистрация» в Vortex.

## Сборка

В Actions запусти Vortex Mobile → Run workflow или отправь изменения в main. В Artifacts появятся ZIP-архивы с тестовым APK, неподписанным APK для релиза и неподписанным IPA. Распакуй нужный архив. Для установки на Android используй подписанный релиз. Тестовая сборка CI использует временный ключ.

Для локальной сборки Android нужны JDK 25, Android SDK 36 и Gradle 9.4.1. Выполни из android команду `gradle :app:assembleRelease :app:assembleDebug`. Подпиши релиз локально через apksigner. Отпечаток SHA-256 первого сертификата Vortex Mobile — `a563795a48799eb9fa2ec299c21a22dbab337ecaff71be6c4057cfe42b8302f9`.

На macOS с Xcode и XcodeGen выполни `bash ios/build.sh`. Результаты появятся в `ios/build/Vortex-iOS-unsigned.ipa` и `ios/build/Vortex-unsigned.xcarchive.zip`. Архив Xcode служит для проверки сборки. Перед отправкой в App Store Connect нужны зарегистрированный идентификатор приложения и подпись Apple Developer Program. Эта сборка не публикует приложение в магазине.

Ключи подписи, пароли, база данных и серверная часть в проект не входят.
