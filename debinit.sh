#!/bin/sh
set -e

# Скрипт, создающтй в текужем каталоге шаблон Makefile и
# подкаталог DEBIAN, с шаблонами скриптов сопровождения.
# Имя пакета указывают в первом аргументе (при отсутствии
# используется имя текущего каталога), а остальные параметры
# задают в DEBIAN/control после выполнения скрипта

RAW_NAME="${1:-$(basename "$(pwd)")}"
PKG_NAME="$(printf '%s' "$RAW_NAME" | tr '[:upper:]_' '[:lower:]-')"

mkdir -p DEBIAN

if [ ! -f DEBIAN/preinst ]; then
cat << 'EOF' > DEBIAN/preinst
#!/bin/sh
set -e

case "$1" in
    install|upgrade)
        :
        ;;
    abort-upgrade)
        :
        ;;
    *)
        :
        ;;
esac

exit 0
EOF
fi

if [ ! -f DEBIAN/postinst ]; then
cat << 'EOF' > DEBIAN/postinst
#!/bin/sh
set -e

case "$1" in
    configure)
        :
        ;;
    abort-upgrade|abort-remove|abort-deconfigure)
        :
        ;;
    *)
        :
        ;;
esac

exit 0
EOF
fi

if [ ! -f DEBIAN/prerm ]; then
cat << 'EOF' > DEBIAN/prerm
#!/bin/sh
set -e

case "$1" in
    remove|upgrade|deconfigure)
        :
        ;;
    failed-upgrade)
        :
        ;;
    *)
        :
        ;;
esac

exit 0
EOF
fi

if [ ! -f DEBIAN/postrm ]; then
cat << 'EOF' > DEBIAN/postrm
#!/bin/sh
set -e

case "$1" in
    purge)
        :
        ;;
    remove|upgrade|failed-upgrade|abort-install|abort-upgrade|disappear)
        :
        ;;
    *)
        :
        ;;
esac

exit 0
EOF
fi

if [ ! -f DEBIAN/control ]; then
cat << EOF > DEBIAN/control
Package:  $PKG_NAME
Version: 0.1
Section: misc
Priority: optional
Architecture: all
Depends:
Maintainer: Package Maintainer <maintainer@example.com>
Description: Short description
EOF
fi

chmod 0755 DEBIAN/preinst DEBIAN/postinst DEBIAN/prerm DEBIAN/postrm

if [ ! -f Makefile ]; then
cat << 'EOF' > Makefile
SHELL := /bin/sh

# Заменить на актуальный путь
TARGET_PATH = /opt/pkg_name

.PHONY: all clean deb

all: deb

# Автоматическая сборка .deb пакета
deb:
	@echo "Чтение шаблона deb-пакета..."
	$(eval PKG_NAME   := $(shell awk '/^Package:/ {print $$2}' DEBIAN/control))
	$(eval BASE_VER   := $(shell awk '/^Version:/ {print $$2}' DEBIAN/control))
	$(eval PKG_ARCH   := $(shell awk '/^Architecture:/ {print $$2}' DEBIAN/control))
	$(eval GIT_REV    := $(shell git rev-list --count HEAD 2>/dev/null || echo 0))
	$(eval PKG_VER    := $(BASE_VER).$(GIT_REV))
	$(eval BUILD_PATH := $(shell mktemp -d /tmp/deb-build.XXXXXX))

	# Перенос готового каталога DEBIAN во временную папку сборки
	@install -d -m 0755 $(BUILD_PATH)/DEBIAN
	@install -m 0755 -t $(BUILD_PATH)/DEBIAN DEBIAN/*
	@chmod 0644 $(BUILD_PATH)/DEBIAN/control
	@sed -i "s/^Version:.*/Version: $(PKG_VER)/" $(BUILD_PATH)/DEBIAN/control

	# Формирование дерева каталогов установки внутри пакета
	@install -d -m 0755 $(BUILD_PATH)$(TARGET_PATH)

	# Копирование файлов в созданные каталоги (без повторения имён файлов)
	# @install -d -m 0755 $(BUILD_PATH)$(TARGET_PATH)/target_dir
	# @install -m 0644 config $(BUILD_PATH)$(TARGET_PATH)/target_dir
	# @install -m 0755 script $(BUILD_PATH)$(TARGET_PATH)/target_dir
	# ....................................................................

	# Подсчет дискового пространства Installed-Size в Кб (без каталога DEBIAN)
	$(eval INSTALLED_SIZE := $(shell du -s --block-size=1024 --exclude=DEBIAN $(BUILD_PATH) | cut -f1))
	@sed -i '/^Installed-Size:/d' $(BUILD_PATH)/DEBIAN/control
	@echo "Installed-Size: $(INSTALLED_SIZE)" >> $(BUILD_PATH)/DEBIAN/control

	@echo "Сборка deb-пакета..."
	@dpkg-deb --build --root-owner-group $(BUILD_PATH) $(PKG_NAME)_$(PKG_VER)_$(PKG_ARCH).deb
	@rm -rf $(BUILD_PATH)
	@echo "Пакет $(PKG_NAME)_$(PKG_VER)_$(PKG_ARCH).deb успешно собран"

clean:
	@rm -f *.deb
EOF
sed -i "s/^TARGET_PATH.*/TARGET_PATH = \/opt\/$PKG_NAME/" Makefile
fi
