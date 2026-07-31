# scollection
Collection of simple scripts

## nspawn@.service и nspawnctl
Юнит и служба управления контейнерами systemd-nspawn.
Контейнер использует оверлей, создаваемый в каталоге /var/lib/<container_name>. В качестве нижнего слоя используетя корень файловой системы.

## nsbox.sh и nsinit.sh
Реализация контейнеров с помощью нативных средств ядра Linux (unshare и pivot_root)

## ifinit.sh
Скрипт, позволяющий по заданной таблице MAC-адресов восстановить имена и IP-адреса хостов

