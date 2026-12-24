SHELL := /bin/sh

# Заменить на актуальный путь
TARGET_PATH = /usr/local/bin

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
	@find . -maxdepth 1 -type f -executable -exec install -m 0755 -t "$(BUILD_PATH)$(TARGET_PATH)" {} +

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
