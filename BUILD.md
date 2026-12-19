# Total Jingle Bells · Сборка и тестирование / Build and test

[Русский](#русский) · [English](#english) · [README](README.md)

## Русский

В ветке `main` хранится документация. Чтобы собрать версию 1.25, получите исходники из тега `v1.25` в отдельную папку.

```sh
git clone --branch v1.25 --depth 1 https://github.com/atticusrock/total-jingle-bells.git total-jingle-bells-1.25
cd total-jingle-bells-1.25
```

Выполняйте команды в Терминале из корня проекта на Mac. Для сборки нужны инструменты командной строки Xcode, для проверки переводов — Python 3, для упаковки DMG — Python 3 и pip.

Сборка 27 использует Core Animation. Оставьте флаг `METAL_SNOW` выключенным.

### Собрать приложение

```sh
./build.sh
```

Скрипт создаёт в корне проекта `Total Jingle Bells.app` для Intel и Apple Silicon, добавляет обе локализации и проверяет локальную подпись ad hoc. Он не подписывает приложение сертификатом Developer ID и не отправляет его на нотариальную проверку Apple.

### Запустить тесты

После сборки выполните команды ниже. Тесты Swift проверяют поведение эффектов, дворника и режимов энергопотребления. Скрипт Python сверяет ключи и параметры форматирования русских и английских строк в собранном приложении.

```sh
swiftc -module-cache-path "$PWD/.build/modules" \
  Sources/Snow.swift Sources/Sweep.swift Sources/Ice.swift Sources/IceFall.swift \
  Sources/Lights.swift Sources/Windows.swift Sources/Hakken.swift Sources/Janitor.swift \
  Sources/Power.swift Tests/main.swift -o .build/tests
.build/tests
python3 Tests/localization.py
```

В графическом сеансе macOS запустите `./Tests/Overlay/run.sh` для сравнения полос снега с полноэкранным эталоном на подключённых дисплеях.

### Создать установочный образ

Извлеките открытый образ Total Jingle Bells, затем выполните команду.

```sh
./package.sh
```

При первом запуске скрипт устанавливает `ds-store` и `mac-alias` в `.build/dmgtools`. Он создаёт и проверяет DMG в корне проекта. Номер версии в имени файла берётся из собранного приложения.

## English

The `main` branch contains documentation. To build version 1.25, clone the `v1.25` tag into a separate directory.

```sh
git clone --branch v1.25 --depth 1 https://github.com/atticusrock/total-jingle-bells.git total-jingle-bells-1.25
cd total-jingle-bells-1.25
```

Run the commands in Terminal from the project root on a Mac. Building requires the Xcode command line tools. Checking translations requires Python 3. Packaging the DMG requires Python 3 and pip.

Build 27 uses Core Animation. Leave `METAL_SNOW` undefined.

### Build the app

```sh
./build.sh
```

The script creates `Total Jingle Bells.app` in the project root for both Intel and Apple Silicon, bundles both languages and verifies the ad hoc signature. It does not sign with Developer ID or submit the app to Apple for notarization.

### Run the tests

Run these commands after building. The Swift tests cover the visual effects, janitor behavior and energy settings. The Python script checks the keys and format placeholders in the Russian and English strings bundled with the app.

```sh
swiftc -module-cache-path "$PWD/.build/modules" \
  Sources/Snow.swift Sources/Sweep.swift Sources/Ice.swift Sources/IceFall.swift \
  Sources/Lights.swift Sources/Windows.swift Sources/Hakken.swift Sources/Janitor.swift \
  Sources/Power.swift Tests/main.swift -o .build/tests
.build/tests
python3 Tests/localization.py
```

Run `./Tests/Overlay/run.sh` in a macOS desktop session to compare snow strips with a full-frame reference on connected displays.

### Create the disk image

Eject any mounted Total Jingle Bells image, then run the packaging script.

```sh
./package.sh
```

On first use, the script installs `ds-store` and `mac-alias` under `.build/dmgtools`. It creates and verifies the DMG in the project root using the version number from the built app.
