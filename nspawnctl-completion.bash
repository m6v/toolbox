_nspawnctl_completion() {
    local cur prev
    # Текущее слово под курсором
    cur="${COMP_WORDS[COMP_CWORD]}"
    # Предыдущее слово в строке
    prev="${COMP_WORDS[COMP_CWORD-1]}"
    
    # Список доступных команд
    local commands="list start stop restart execute show destroy"

    # 1. Если предыдущее слово — команда, требующая имя контейнера
    case "${prev}" in
        start|stop|restart|execute|show|destroy)
            # Получаем список контейнеров nspawn через machinectl (только имена, убирая заголовок)
            local containers=$(machinectl list --all --no-legend | awk '{print $1}' | grep -v '^\.host$')
            
            COMPREPLY=( $(compgen -W "${containers}" -- "$cur") )
            return 0
            ;;
        list)
            # После команды 'list' аргументы не требуются
            return 0
            ;;
    esac

    # 2. Если вводится самый первый аргумент — дополняем основную команду
    if [ $COMP_CWORD -eq 1 ]; then
        COMPREPLY=( $(compgen -W "${commands}" -- "$cur") )
        return 0
    fi
}

# Привязка автодополнения к имени утилиты nspawnctl
complete -F _nspawnctl_completion nspawnctl
