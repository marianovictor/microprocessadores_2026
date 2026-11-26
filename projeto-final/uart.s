# ==============================================================================
# uart.s - Comunicacao Serial via JTAG UART (Log de Rodadas e Fim de Jogo)
# ==============================================================================

.equ UART_DATA, 0x10001000
.equ UART_CTRL, 0x10001004

.data
STR_RODADA:    .asciz "Rodada "
STR_ALVO:      .asciz " | Alvo: "
STR_RESP:      .asciz " | Resposta: "
STR_ACERTO:    .asciz " | ACERTO | Pontos: "
STR_ERRO:      .asciz " | ERRO | Vidas: "
STR_FIM1:      .asciz "=== FIM DE JOGO === Pontuacao final: "
STR_FIM2:      .asciz " | Sequencia: "
STR_NL:        .asciz "\n"

# Tabela ASCII para conversao 0..15 (com b e d minusculos como nos displays)
TABELA_HEX_ASCII:
    .ascii "0123456789AbCdEF"

.text
.global UART_LOG_RODADA
.global UART_LOG_FIM

# Envia 1 caractere ASCII em r4 (aguarda espaco livre na FIFO WSPACE)
UART_PUTC:
    movia r8, UART_CTRL
ESPERA_FIFO:
    ldwio r9, 0(r8)
    srli  r9, r9, 16            # Bits [31:16] = WSPACE
    beq   r9, r0, ESPERA_FIFO

    movia r8, UART_DATA
    stwio r4, 0(r8)
    ret

# Envia string terminada em '\0' cujo endereco esta em r4
UART_PUTS:
    subi  sp, sp, 8
    stw   ra, 0(sp)
    stw   r16, 4(sp)

    mov   r16, r4
LOOP_STR:
    ldbu  r4, 0(r16)
    beq   r4, r0, FIM_STR
    call  UART_PUTC
    addi  r16, r16, 1
    br    LOOP_STR

FIM_STR:
    ldw   ra, 0(sp)
    ldw   r16, 4(sp)
    addi  sp, sp, 8
    ret

# Imprime numero de 2 digitos (00 a 10) em r4
UART_PRINT_2D:
    subi  sp, sp, 8
    stw   ra, 0(sp)
    stw   r16, 4(sp)

    mov   r16, r4               # Preserva o numero da rodada em r16
    movi  r8, 10
    blt   r16, r8, MENOR_10
    movi  r4, '1'
    call  UART_PUTC
    movi  r4, '0'
    call  UART_PUTC
    br    FIM_2D

MENOR_10:
    movi  r4, '0'
    call  UART_PUTC
    addi  r4, r16, '0'          # Usa r16 preservado em vez de r9
    call  UART_PUTC

FIM_2D:
    ldw   ra, 0(sp)
    ldw   r16, 4(sp)
    addi  sp, sp, 8
    ret

# Imprime pontuacao de 0 a 100 em r4
UART_PRINT_PONTOS:
    subi  sp, sp, 8
    stw   ra, 0(sp)
    stw   r16, 4(sp)

    mov   r16, r4
    bne   r16, r0, TESTA_100
    movi  r4, '0'
    call  UART_PUTC
    br    FIM_PTS

TESTA_100:
    movi  r8, 100
    bne   r16, r8, DEZENAS_PTS
    movi  r4, '1'
    call  UART_PUTC
    movi  r4, '0'
    call  UART_PUTC
    movi  r4, '0'
    call  UART_PUTC
    br    FIM_PTS

DEZENAS_PTS:
    # Como pontos sao multiplos de 10 (10..90), conta quantos 10 cabem
    movi  r9, 0
LOOP_DEZ:
    movi  r8, 10
    blt   r16, r8, IMPRIME_DEZ
    subi  r16, r16, 10
    addi  r9, r9, 1
    br    LOOP_DEZ

IMPRIME_DEZ:
    addi  r4, r9, '0'
    call  UART_PUTC
    movi  r4, '0'
    call  UART_PUTC

FIM_PTS:
    ldw   ra, 0(sp)
    ldw   r16, 4(sp)
    addi  sp, sp, 8
    ret

# Imprime 1 digito hexadecimal (0..15) em r4
UART_PRINT_HEX:
    subi  sp, sp, 4
    stw   ra, 0(sp)

    andi  r4, r4, 0xF
    movia r8, TABELA_HEX_ASCII
    add   r8, r8, r4
    ldbu  r4, 0(r8)
    call  UART_PUTC

    ldw   ra, 0(sp)
    addi  sp, sp, 4
    ret

# ------------------------------------------------------------------------------
# UART_LOG_RODADA:
# r4 = rodada (1..10) | r5 = alvo | r6 = resposta SW | r7 = acerto (1=sim, 0=nao)
# 5o argumento na pilha 0(sp) = pontos (se acerto) ou vidas (se erro)
# ------------------------------------------------------------------------------
UART_LOG_RODADA:
    ldw   r8, 8(sp)             # Le o 5o argumento (pontos ou vidas) gravado em 8(sp)
    subi  sp, sp, 24
    stw   ra, 0(sp)
    stw   r16, 4(sp)
    stw   r17, 8(sp)
    stw   r18, 12(sp)
    stw   r19, 16(sp)
    stw   r20, 20(sp)

    mov   r16, r4               # rodada
    mov   r17, r5               # alvo
    mov   r18, r6               # resposta
    mov   r19, r7               # flag acerto
    mov   r20, r8               # pontos ou vidas

    movia r4, STR_RODADA
    call  UART_PUTS
    mov   r4, r16
    call  UART_PRINT_2D

    movia r4, STR_ALVO
    call  UART_PUTS
    mov   r4, r17
    call  UART_PRINT_HEX

    movia r4, STR_RESP
    call  UART_PUTS
    mov   r4, r18
    call  UART_PRINT_HEX

    beq   r19, r0, LOG_FOI_ERRO

    movia r4, STR_ACERTO
    call  UART_PUTS
    mov   r4, r20
    call  UART_PRINT_PONTOS
    br    LOG_QUEBRA

LOG_FOI_ERRO:
    movia r4, STR_ERRO
    call  UART_PUTS
    addi  r4, r20, '0'
    call  UART_PUTC

LOG_QUEBRA:
    movia r4, STR_NL
    call  UART_PUTS

    ldw   ra, 0(sp)
    ldw   r16, 4(sp)
    ldw   r17, 8(sp)
    ldw   r18, 12(sp)
    ldw   r19, 16(sp)
    ldw   r20, 20(sp)
    addi  sp, sp, 24
    ret

# ------------------------------------------------------------------------------
# UART_LOG_FIM:
# r4 = pontuacao final | r5 = endereco vetor HISTORICO | r6 = total de rodadas
# ------------------------------------------------------------------------------
UART_LOG_FIM:
    subi  sp, sp, 16
    stw   ra, 0(sp)
    stw   r16, 4(sp)
    stw   r17, 8(sp)
    stw   r18, 12(sp)

    mov   r16, r4               # pontuacao final
    mov   r17, r5               # ponteiro historico
    mov   r18, r6               # quantidade de rodadas jogadas

    movia r4, STR_FIM1
    call  UART_PUTS
    mov   r4, r16
    call  UART_PRINT_PONTOS

    movia r4, STR_FIM2
    call  UART_PUTS

LOOP_HIST:
    beq   r18, r0, FIM_LOG_FINAL
    ldbu  r4, 0(r17)
    call  UART_PRINT_HEX
    addi  r17, r17, 1
    subi  r18, r18, 1
    br    LOOP_HIST

FIM_LOG_FINAL:
    movia r4, STR_NL
    call  UART_PUTS

    ldw   ra, 0(sp)
    ldw   r16, 4(sp)
    ldw   r17, 8(sp)
    ldw   r18, 12(sp)
    addi  sp, sp, 16
    ret