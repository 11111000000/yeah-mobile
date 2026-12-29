# Аудит рефлексии и hidden-API (Android 17)

Дата: 2026-12-29. Документ-находка, не правка кода. Предмет:
`build/emacs/java/org/gnu/emacs/EmacsNoninteractive.java` (227 строк,
дерево сборки Emacs 31.1 с мобильными правками; файл вне git — он в
`build/`, см. AGENTS.md «The working tree»).

## Как читать этот документ

Каждое утверждение помечено:

- **[читано]** — установлено чтением файла выше (строки даны по нему);
- **[внешнее]** — общедоступная документация платформы Android (в этом
  репозитории не проверяется);
- **[гипотеза]** — разумное предположение, которым этот документ просит
  кого-то проверить.

## Что делает этот код и почему он вообще рефлексивен

[читано] `main` (L80+) поднимает контекст приложения вручную: файл
стартует не через ActivityManager, а через `app_process(64)`, который
вызывает `libandroid-emacs.so` (комментарий L32-41). Процесс app_process
не получает Context от системы, поэтому код сам добирает внутренние
классы платформы: `ActivityThread` → `LoadedApk` → `ContextImpl`, чтобы
построить контекст и class loader APK и перезагрузить в нём же
`EmacsNoninteractive.main1` (чтобы `EmacsNative` нашёл библиотеки APK).
Это единственная точка всего Java-дерева payload, где есть
`setAccessible`: проверено `grep -l` по `build/emacs/java/org/gnu/emacs/*.java`
— один файл, три строки (L169, L185, L217).

## Инвентарь рефлексивных доступов

Номера строк — по файлу как он собран 2026-12-29.

| # | Строки | Член | Класс | Статус в API | Публичная альтернатива |
|---|--------|------|-------|--------------|----------------------|
| 1 | L100 | `Class.forName("android.app.ActivityThread")` | ActivityThread | hidden | нет: из app_process Activity/Service не существует |
| 2 | L103 | `getMethod("systemMain")` | ActivityThread | hidden static | нет |
| 3 | L112 | `Class.forName("android.app.LoadedApk")` | LoadedApk | hidden | нет |
| 4 | L130 | `getMethod("getPackageInfo", String, int)` | ActivityThread | hidden | нет |
| 5 | L140, L143 | `Class.forName("android.content.res.CompatibilityInfo")`, `getPackageInfo(String, CompatibilityInfo, int)` | те же | hidden (ветка для старых версий) | нет |
| 6 | L162, **L166-171** | `ContextImpl.getDeclaredMethod("createAppContext", ActivityThread, LoadedApk)` + `setAccessible(true)` (L169) + invoke | ContextImpl | hidden | нет |
| 7 | **L180-181** | `ActivityThread.getDeclaredMethod("getSystemContext")` + invoke | ActivityThread | hidden | нет |
| 8 | **L182-187** | `ContextImpl.getDeclaredMethod("createPackageContext", String, int)` + `setAccessible(true)` (L185) + invoke | ContextImpl | hidden-обход | частично: `Context.createPackageContext` — публичный метод `Context`; рефлексия идёт по классу `ContextImpl` вместо вызова через `Context` (ветка только для старых Android, L175-177 комментарий) **[гипотеза: через публичный `Context` работало бы и здесь]** |
| 9 | L196 | `LoadedApk.getDeclaredMethod("getClassLoader")` + invoke | LoadedApk | hidden | нет для LoadedApk без контекста; `Context.getClassLoader()` появляется только после #6/#8 |
| 10 | L213-218 | `loadClass("org.gnu.emacs.EmacsNoninteractive")`, `getMethod("main1",…)`, `setAccessible(true)` (L217), invoke | свой собственный класс | не hidden | это своя загрузка своего класса; risk = нулевой **[читано]** |

Плюс расплата за форк: строка пакета зашита в коде —
`"org.yeah.mobile"` встречается в файле 3 раза (grep 2026-12-29);
переименование пакета в манифесте без правки этих строк сломало бы #4/#5/#8.
Сейчас согласовано: манифест `package="org.yeah.mobile"`
(`build/emacs/java/AndroidManifest.xml` L28; rewrite в
`scripts/build-yeah-mobile.sh` L68). **[читано]**

## Риск: hidden-API enforcement, Android 17

- [внешнее] Ограничение non-SDK интерфейсов действует с Android 9
  (API 28) и ужесточается каждым релизом: списки blocked-методов
  растут, `setAccessible(true)` на hidden-членах platform-класса может
  дать `NoSuchMethodException`.
- [читано] `android:targetSdkVersion="36"` (манифест L209,
  `minSdkVersion="22"`). Чем выше targetSdk, тем строже применяется
  enforced-политика к приложению.
- [внешнее] Ветки с запасными путями (L138-151, L175-188) задуманы
  как совместимость со *старыми* Android; от нового релиза платформы
  они не защищают — если `createAppContext` исчезнет/запретится,
  код упадёт в ветку `getSystemContext`/`createPackageContext`, а та
  бьётся в те же скрытые классы.
- [гипотеза] Конкретно Android 17: на 2026-12-29 в этом репозитории нет
  данных о том, что хоть один из десяти доступов выше попал в
  blocked-лист Android 17. Известный соседний факт: установка v0.69
  отказывала на Android 17 по причине подписи, а не рефлексии
  (`scripts/publish-release.sh` L73 — история «the v0.69 Android 17
  refusal looked identical for both»). Проверять надо прогоном
  `scripts/smoke-install.sh` на телефоне владельца и — отдельно —
  запуском noninteractive-Emacs (этот путь не трогает `am start`
  обычного Activity, он свой).

## Риск: static-final

- [читано] В этом файле нет ни `getDeclaredField`, ни `Field.set` —
  только `Method`. Утверждение «`main1`-путь ломается об
  static-final-ограничения Android 17» для этого файла ложно: риска
  нет, потому что нет приёма.
- [гипотеза] Опасность static-final лежит в других местах дерева
  Emacs-for-Android (известный приём upstream — правка final-полей
  платформы); в этом payload по `grep -l setAccessible` других файлов
  не найдено, но grep по `getDeclaredField` по всему дереву на момент
  аудита не делался — **открытая проверка**, записать в результат
  прогона гейта.

## Что можно сделать (remediation, не решено здесь)

1. Держать этот путь под наблюдением: noninteractive-Emacs — самый
   хрупкий путь запуска (единственный пользователь скрытых классов,
   инвентарь выше).
2. Если Android N+1 заблокирует #6 — кандидат обхода: строить контекст
   через `Context.createPackageContext` публичного API после получения
   какого-либо Context (ветка #7 уже возвращает контекст); для этого
   noninteractive-процессу нужен хотя бы служебный контекст — вопрос к
   архитектуре `app_process`-старта, upstream Emacs это место не
   трогал с тех пор, как targetSdk был ниже. **[гипотеза]**
3. Синхронизировать список с upstream: этот файл — GNU Emacs с
   мобильными правками (Copyright L19 2023-2026 FSF); при росте
   blocked-листов правка скорее придёт сверху, чем отсюда.

## Как воспроизвести факты документа

```sh
F=/home/az/Projects/yeah-mobile/build/emacs/java/org/gnu/emacs/EmacsNoninteractive.java
grep -n 'Class.forName\|getMethod\|getDeclaredMethod\|setAccessible' "$F"
grep -c 'org.yeah.mobile' "$F"                     # 3
grep -l 'setAccessible' .../org/gnu/emacs/*.java   # только этот файл
grep -n 'package=' .../AndroidManifest.xml          # org.yeah.mobile, L28
grep -n 'targetSdkVersion' .../AndroidManifest.xml  # 36, L209
```
