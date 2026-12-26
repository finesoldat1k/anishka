# QuickJS-ng

`quickjs-amalgam.zip` — [исходники QuickJS-ng v0.19.0](https://github.com/quickjs-ng/quickjs/releases/download/v0.19.0/quickjs-amalgam.zip)
из официального релиза, без изменений. Архив не содержит готовых бинарников.
Он хранится в репозитории для воспроизводимых офлайн-сборок.

[CMake](../../native/CMakeLists.txt) проверяет SHA-256 архива перед распаковкой
и компилирует только движок, без `QJS_BUILD_LIBC`. При обновлении замените
архив, сверьте хеш с опубликованным в релизе, обновите ссылку и [лицензию](LICENSE),
затем выполните [проверки источников](../../docs/development/source-modules.md).
