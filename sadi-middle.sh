#!/usr/bin/env bash
# ==============================================================================
# SCRIPT: SADI - MIDDLE
# AUTOR: Manuel Sadi Kufika
# DESCRIÇÃO: Framework Modular de Reconhecimento, Enumeração e Análise Web
# AVISO: Utilize apenas em ambientes autorizados e para fins educacionais/lab.
# VERSÃO: 1.1 (revisão de robustez)
# ==============================================================================

set -u
set -o pipefail

# ------------------------------------------------------------------------------
# Cores
# ------------------------------------------------------------------------------
readonly RED="\033[1;31m"
readonly GREEN="\033[1;32m"
readonly YELLOW="\033[1;33m"
readonly BLUE="\033[1;34m"
readonly CYAN="\033[1;36m"
readonly NC="\033[0m" # Sem cor

# Timeout padrão (segundos) para chamadas curl, evita o script "pendurar"
readonly CURL_TIMEOUT=10
readonly CURL_CONN_TIMEOUT=5

# ------------------------------------------------------------------------------
# Utilitários genéricos
# ------------------------------------------------------------------------------

# Garante retorno limpo ao menu quando o utilizador prime Ctrl+C dentro de um módulo
trap 'echo -e "\n${YELLOW}[!] Interrompido pelo utilizador (Ctrl+C). A retornar ao menu...${NC}"; sleep 1' SIGINT

banner() {
    clear
    echo -e "${CYAN}"
    if command -v figlet &> /dev/null; then
        figlet -f slant "SADI - MIDDLE"
    else
        echo "====================================================="
        echo "                 SADI - MIDDLE                       "
        echo "====================================================="
    fi
    echo -e "${NC}"
    echo -e "${GREEN}      Criado por: Manuel Sadi Kufika                 ${NC}"
    echo -e "${CYAN}====================================================${NC}"
}

pausa() {
    echo -e "\n${YELLOW}[Pressione Enter para retornar ao menu principal]${NC}"
    read -r _ || true
}

# Verifica se um comando existe; se não existir, avisa e devolve 1 (sem matar o script)
requer_comando() {
    local cmd="$1"
    local dica="${2:-}"
    if ! command -v "$cmd" &> /dev/null; then
        echo -e "${RED}[!] Ferramenta '${cmd}' não encontrada.${NC}"
        [ -n "$dica" ] && echo -e "${YELLOW}    Sugestão: ${dica}${NC}"
        return 1
    fi
    return 0
}

# Pede um valor não vazio ao utilizador, repete até receber algo válido ou o utilizador cancelar com 'q'
ler_nao_vazio() {
    local prompt="$1"
    local -n destino_ref="$2"
    while true; do
        if ! read -r -p "$prompt" destino_ref; then
            return 1
        fi
        if [ -n "${destino_ref// }" ]; then
            return 0
        fi
        echo -e "${RED}[!] Valor não pode ser vazio. Digite 'q' para cancelar.${NC}"
        if ! read -r -p "" destino_ref; then
            return 1
        fi
        if [[ "$destino_ref" == "q" || "$destino_ref" == "Q" ]]; then
            return 1
        fi
    done
}

# Validação básica de hostname/IP (evita injeção de flags tipo "-oG" ou strings vazias)
validar_alvo() {
    local alvo="$1"
    if [ -z "$alvo" ]; then
        return 1
    fi
    if [[ "$alvo" == -* ]]; then
        echo -e "${RED}[!] Alvo inválido: não pode começar com '-'.${NC}"
        return 1
    fi
    # aceita hostname, IPv4, IPv6 simplificado
    if [[ "$alvo" =~ ^[A-Za-z0-9._:-]+$ ]]; then
        return 0
    fi
    echo -e "${RED}[!] Alvo contém caracteres não permitidos.${NC}"
    return 1
}

# Validação básica de URL
validar_url() {
    local url="$1"
    if [[ "$url" =~ ^https?:// ]]; then
        return 0
    fi
    echo -e "${RED}[!] URL inválida. Deve começar com http:// ou https://${NC}"
    return 1
}

# curl com timeouts sensatos para nunca "pendurar" o script indefinidamente
curl_seguro() {
    curl --connect-timeout "$CURL_CONN_TIMEOUT" --max-time "$CURL_TIMEOUT" "$@"
}

# ------------------------------------------------------------------------------
# Módulo 1: Footprinting & DNS
# ------------------------------------------------------------------------------
modulo_footprinting() {
    clear
    echo -e "${BLUE}=== 1. FOOTPRINTING & DNS ===${NC}"
    local alvo
    if ! ler_nao_vazio "Digite o Alvo (ex: exemplo.com ou IP): " alvo; then
        echo -e "${YELLOW}[!] Operação cancelada.${NC}"
        pausa
        return
    fi
    if ! validar_alvo "$alvo"; then
        pausa
        return
    fi

    echo -e "\n${GREEN}[*] Obtendo IP e Registo do Alvo...${NC}"
    if command -v host &> /dev/null; then
        host "$alvo" 2>/dev/null || echo -e "${YELLOW}[!] 'host' não devolveu resultado.${NC}"
    elif command -v nslookup &> /dev/null; then
        nslookup "$alvo"
    else
        echo -e "${RED}[!] Nem 'host' nem 'nslookup' disponíveis. Instale dnsutils/bind-utils.${NC}"
    fi

    echo -e "\n${GREEN}[*] Consulta DNS Avançada & Subdomínios básicos (dig)...${NC}"
    if requer_comando dig "apt install dnsutils / dnf install bind-utils"; then
        dig "$alvo" any +noall +answer 2>/dev/null || echo -e "${YELLOW}[!] 'dig' não devolveu resposta para esse alvo.${NC}"
    fi

    pausa
}

# ------------------------------------------------------------------------------
# Módulo 2: Rede & Hosts Ativos
# ------------------------------------------------------------------------------
modulo_rede() {
    clear
    echo -e "${BLUE}=== 2. VARREDURA DE REDE & HOSTS ATIVOS ===${NC}"
    local alvo
    if ! ler_nao_vazio "Digite o IP ou Domínio Alvo: " alvo; then
        echo -e "${YELLOW}[!] Operação cancelada.${NC}"
        pausa
        return
    fi
    if ! validar_alvo "$alvo"; then
        pausa
        return
    fi

    echo -e "\n${GREEN}[*] Verificando Hosts Ativos (Ping Sweep)...${NC}"
    if requer_comando ping; then
        ping -c 3 -W 2 "$alvo" || echo -e "${YELLOW}[!] Alvo não respondeu ao ping (pode estar a filtrar ICMP).${NC}"
    fi

    echo -e "\n${GREEN}[*] Identificando SO e Executando Scan Furtivo (SYN Scan)...${NC}"
    if requer_comando nmap "apt install nmap / dnf install nmap"; then
        if [ "$(id -u)" -eq 0 ]; then
            nmap -sS -O -T4 "$alvo"
        elif command -v sudo &> /dev/null; then
            echo -e "${YELLOW}[!] SYN scan e deteção de SO requerem privilégios root; a pedir sudo...${NC}"
            sudo nmap -sS -O -T4 "$alvo"
        else
            echo -e "${YELLOW}[!] Sem root/sudo disponível. A executar scan TCP connect (-sT) sem deteção de SO.${NC}"
            nmap -sT -T4 "$alvo"
        fi
    fi

    pausa
}

# ------------------------------------------------------------------------------
# Módulo 3: Enumeração de Serviços & Análise Web
# ------------------------------------------------------------------------------
modulo_web() {
    clear
    echo -e "${BLUE}=== 3. ENUMERAÇÃO DE SERVIÇOS & ANÁLISE WEB ===${NC}"
    local alvo_web
    if ! ler_nao_vazio "Digite o URL do Alvo (ex: http://alvo.com): " alvo_web; then
        echo -e "${YELLOW}[!] Operação cancelada.${NC}"
        pausa
        return
    fi
    if ! validar_url "$alvo_web"; then
        pausa
        return
    fi
    if ! requer_comando curl; then
        pausa
        return
    fi

    echo -e "\n${GREEN}[*] Analisando Cabeçalhos HTTP (Linguagem, Servidor, Directory Listing)...${NC}"
    if ! curl_seguro -I -s "$alvo_web"; then
        echo -e "${RED}[!] Não foi possível conectar ao alvo (timeout ou host inacessível).${NC}"
    fi

    echo -e "\n${GREEN}[*] Verificando Information Disclosure com User-Agent customizado...${NC}"
    curl_seguro -s -I -A "Mozilla/5.0 (SADI-MIDDLE Scanner)" "$alvo_web" \
        || echo -e "${RED}[!] Segunda requisição falhou.${NC}"

    pausa
}

# ------------------------------------------------------------------------------
# Módulo 4: Testes Web Avançados
# ------------------------------------------------------------------------------
modulo_waf_bypass() {
    local url
    if ! ler_nao_vazio "URL Alvo: " url || ! validar_url "$url"; then
        return
    fi
    requer_comando curl || return
    echo -e "${GREEN}[*] Enviando requisição com Headers de evasão/WAF Bypass...${NC}"
    curl_seguro -s -H "X-Forwarded-For: 127.0.0.1" -H "X-Originating-IP: 127.0.0.1" "$url" | head -n 30
}

modulo_sqli_dica() {
    local url
    read -r -p "URL Alvo (opcional, apenas para exemplo): " url
    echo -e "${YELLOW}[!] Dica para SQLi (Union/Error Based):${NC}"
    echo "Payloads clássicos de teste: ' OR 1=1 -- , UNION SELECT null,null,null -- "
    if [ -n "$url" ]; then
        echo "Exemplo com sqlmap: sqlmap -u \"${url}?id=1\" --batch"
    else
        echo "Exemplo com sqlmap: sqlmap -u \"http://alvo.com/pagina.php?id=1\" --batch"
    fi
}

modulo_cookies() {
    local url cook
    if ! ler_nao_vazio "URL Alvo: " url || ! validar_url "$url"; then
        return
    fi
    read -r -p "String de Cookies (ex: session=xyz123): " cook
    requer_comando curl || return
    echo -e "${GREEN}[*] Acedendo com Cookies...${NC}"
    curl_seguro -s -b "$cook" "$url"
}

modulo_xss() {
    local url_xss payload
    if ! ler_nao_vazio "URL Alvo vulnerável a parâmetro GET (ex: http://site.com/page.php?search=): " url_xss \
        || ! validar_url "$url_xss"; then
        return
    fi
    requer_comando curl || return
    payload="<script>alert(1)</script>"
    echo -e "${GREEN}[*] Testando payload XSS: ${payload}${NC}"
    local resposta
    resposta=$(curl_seguro -s -G "$url_xss" --data-urlencode "q=${payload}" 2>/dev/null)
    if [ -z "$resposta" ]; then
        # fallback: alguns alvos esperam o payload colado diretamente ao URL fornecido
        resposta=$(curl_seguro -s "${url_xss}${payload}" 2>/dev/null)
    fi
    if echo "$resposta" | grep -qi "<script>alert(1)</script>"; then
        echo -e "${RED}[!] Possível XSS refletido detetado!${NC}"
    else
        echo -e "${GREEN}Nenhum sinal direto detetado nesta resposta.${NC}"
    fi
}

modulo_web_avancado() {
    clear
    echo -e "${BLUE}=== 4. TESTES WEB AVANÇADOS ===${NC}"
    echo "1. Simular WAF Bypass (Headers personalizados)"
    echo "2. Verificar injeção SQL (Union/Error Based - Conceitual)"
    echo "3. Testar com Cookies de Acesso"
    echo "4. Teste básico de XSS (Cross Site Scripting)"
    local subop
    read -r -p "Escolha o sub-módulo: " subop

    case "$subop" in
        1) modulo_waf_bypass ;;
        2) modulo_sqli_dica ;;
        3) modulo_cookies ;;
        4) modulo_xss ;;
        *) echo -e "${RED}[!] Sub-opção inválida.${NC}" ;;
    esac
    pausa
}

# ------------------------------------------------------------------------------
# Módulo 5: Utilitários & Pós-Exploração
# ------------------------------------------------------------------------------
modulo_hash() {
    local hashmd5
    read -r -p "Introduza a hash MD5: " hashmd5
    if [[ ! "$hashmd5" =~ ^[a-fA-F0-9]{32}$ ]]; then
        echo -e "${RED}[!] Isto não parece uma hash MD5 válida (esperado 32 caracteres hexadecimais).${NC}"
        return
    fi
    requer_comando curl || return
    echo -e "${GREEN}[*] Consultando base de dados pública para a hash: $hashmd5${NC}"
    curl_seguro -s "https://api.hashify.net/hash/md5/hex?text=$hashmd5" 2>/dev/null \
        || echo -e "${YELLOW}[!] Consulta online indisponível (sem rede ou serviço em baixo).${NC}"
    echo -e "\nOu use localmente com wordlist: hashcat -m 0 -a 0 '$hashmd5' /caminho/wordlist.txt"
}

modulo_servidor() {
    echo "1. Servidor HTTP Python (Porta 8080)"
    echo "2. Listener Netcat (Porta 4444)"
    local servop
    read -r -p "Escolha: " servop
    case "$servop" in
        1)
            if requer_comando python3; then
                echo -e "${GREEN}[*] A iniciar Servidor HTTP em Python na porta 8080...${NC}"
                echo -e "${YELLOW}[i] Prima Ctrl+C para parar o servidor e voltar ao menu.${NC}"
                python3 -m http.server 8080 || echo -e "${RED}[!] Falha ao iniciar o servidor (porta ocupada?).${NC}"
            fi
            ;;
        2)
            if requer_comando nc "apt install netcat-openbsd"; then
                echo -e "${GREEN}[*] A escutar na porta 4444 com Netcat...${NC}"
                echo -e "${YELLOW}[i] Prima Ctrl+C para parar o listener e voltar ao menu.${NC}"
                nc -lvnp 4444 || echo -e "${RED}[!] Falha ao iniciar o listener (porta ocupada ou sem permissão?).${NC}"
            fi
            ;;
        *)
            echo -e "${RED}[!] Opção inválida.${NC}"
            ;;
    esac
}

modulo_shell_helper() {
    echo -e "${YELLOW}[!] Shell Upload Helper (apenas referência educacional):${NC}"
    echo "Certifique-se de validar extensões perigosas (.php, .phtml, .phar) e bypass de Content-Type (ex: image/jpeg)."
    echo "Lembre-se: isto só deve ser testado em alvos próprios ou com autorização explícita por escrito."
}

modulo_utilitarios() {
    clear
    echo -e "${BLUE}=== 5. UTILITÁRIOS & PÓS-EXPLORAÇÃO ===${NC}"
    echo "1. Descriptografar / Consultar Hash MD5 (Wordlist local ou API online)"
    echo "2. Criar Servidor Externo (Python HTTP / Netcat Listener)"
    echo "3. Gerar/Verificar Shell Upload Helper"
    local utilop
    read -r -p "Escolha o utilitário: " utilop

    case "$utilop" in
        1) modulo_hash ;;
        2) modulo_servidor ;;
        3) modulo_shell_helper ;;
        *) echo -e "${RED}[!] Opção inválida.${NC}" ;;
    esac
    pausa
}

# ------------------------------------------------------------------------------
# Menu principal
# ------------------------------------------------------------------------------
main() {
    while true; do
        banner
        echo -e "${YELLOW}[+] MENU PRINCIPAL:${NC}"
        echo " 1. Footprinting, IP & Consulta / Enumeração DNS"
        echo " 2. Verificação de Hosts Ativos & Scan Furtivo (TCP/UDP/SO)"
        echo " 3. Enumeração de Serviços & Análise Web (Directory Listing / Tech)"
        echo " 4. Testes Web Avançados (SQLi Union/Error, WAF Bypass, Cookies, XSS)"
        echo " 5. Utilitários (Consulta MD5, Servidor Externo, Shell Upload Helper)"
        echo " 0. Sair"
        echo -e "${CYAN}====================================================${NC}"

        local opcao
        if ! read -r -p "Escolha uma opção: " opcao; then
            echo -e "\n${RED}[!] Entrada terminada (EOF). A sair do SADI - MIDDLE.${NC}"
            exit 1
        fi

        case "$opcao" in
            1) modulo_footprinting ;;
            2) modulo_rede ;;
            3) modulo_web ;;
            4) modulo_web_avancado ;;
            5) modulo_utilitarios ;;
            0)
                echo -e "${GREEN}A sair do SADI - MIDDLE. Até breve, Manuel!${NC}"
                exit 0
                ;;
            *)
                echo -e "${RED}Opção inválida!${NC}"
                sleep 1
                ;;
        esac
    done
}

main
