/* uart.s - Comunicacao Serial via JTAG UART (Log de Rodadas e Fim de Jogo) */

.equ UART_DATA, 0x10001000 /* registrador de dados JTAG UART */
.equ UART_CTRL, 0x10001004 /* registrador de controle (WSPACE) */

.data
STR_RODADA: .asciz "Rodada "
STR_ALVO:   .asciz " | Alvo: "
STR_RESP:   .asciz " | Resposta: "
STR_ACERTO: .asciz " | ACERTO | Pontos: "
STR_ERRO:   .asciz " | ERRO | Vidas: "
STR_FIM1:   .asciz "=== FIM DE JOGO === Pontuacao final: "
STR_FIM2:   .asciz " | Sequencia: "
STR_NL:     .asciz "\n"

/* Tabela ASCII para conversao 0..15 (com b e d minusculos como nos displays) */
TABELA_HEX_ASCII:
    .ascii "0123456789AbCdEF"

.text
.global UART_LOG_RODADA
.global UART_LOG_FIM

/* UART_PUTC: Envia 1 caractere ASCII em r4 (aguarda espaco livre na FIFO WSPACE) */
UART_PUTC:
    movia r8, UART_CTRL /* r8 = endereco do registrador de controle */
ESPERA_FIFO:
    ldwio r9, 0(r8) /* r9 = valor atual de controle da UART */
    srli  r9, r9, 16 /* isola campo WSPACE (bits [31:16]) */
    beq   r9, r0, ESPERA_FIFO /* se WSPACE == 0 (FIFO cheia), aguarda */

    movia r8, UART_DATA /* r8 = endereco do registrador de dados */
    stwio r4, 0(r8) /* escreve o caractere (r4) na FIFO de saida */
    ret

/* UART_PUTS: Envia string terminada em '\0' cujo endereco esta em r4 */
UART_PUTS:
    subi  sp, sp, 8 /* abre 8 bytes na pilha (ra e r16) */
    stw   ra, 0(sp) /* salva endereco de retorno */
    stw   r16, 4(sp) /* salva r16 */

    mov   r16, r4 /* r16 = ponteiro atual na string */
LOOP_STR:
    ldbu  r4, 0(r16) /* r4 = caractere atual (1o arg de UART_PUTC) */
    beq   r4, r0, FIM_STR /* se chegou no '\0', encerra */
    call  UART_PUTC
    addi  r16, r16, 1 /* avanca ponteiro para o proximo byte */
    br    LOOP_STR

FIM_STR:
    ldw   ra, 0(sp) /* restaura ra */
    ldw   r16, 4(sp) /* restaura r16 */
    addi  sp, sp, 8 /* fecha frame da pilha */
    ret

/* UART_PRINT_2D: Imprime numero de 2 digitos (00 a 10) em r4 */
UART_PRINT_2D:
    subi  sp, sp, 8 /* abre 8 bytes na pilha */
    stw   ra, 0(sp) /* salva ra */
    stw   r16, 4(sp) /* salva r16 */

    mov   r16, r4 /* preserva o numero da rodada em r16 */
    movi  r8, 10 /* r8 = 10 para comparacao */
    blt   r16, r8, MENOR_10 /* se valor < 10, imprime com zero a esquerda */
    movi  r4, '1' /* r4 = '1' */
    call  UART_PUTC
    movi  r4, '0' /* r4 = '0' */
    call  UART_PUTC
    br    FIM_2D

MENOR_10:
    movi  r4, '0' /* r4 = '0' */
    call  UART_PUTC
    addi  r4, r16, '0' /* converte unidade (r16) para ASCII */
    call  UART_PUTC

FIM_2D:
    ldw   ra, 0(sp) /* restaura ra */
    ldw   r16, 4(sp) /* restaura r16 */
    addi  sp, sp, 8 /* fecha frame da pilha */
    ret

/* UART_PRINT_PONTOS: Imprime pontuacao de 0 a 100 em r4 */
UART_PRINT_PONTOS:
    subi  sp, sp, 8 /* abre 8 bytes na pilha */
    stw   ra, 0(sp) /* salva ra */
    stw   r16, 4(sp) /* salva r16 */

    mov   r16, r4 /* r16 = pontuacao recebida */
    bne   r16, r0, TESTA_100 /* se != 0, testa se e 100 */
    movi  r4, '0' /* r4 = '0' */
    call  UART_PUTC
    br    FIM_PTS

TESTA_100:
    movi  r8, 100 /* r8 = 100 */
    bne   r16, r8, DEZENAS_PTS /* se != 100, trata de 10 a 90 */
    movi  r4, '1' /* r4 = '1' */
    call  UART_PUTC
    movi  r4, '0' /* r4 = '0' */
    call  UART_PUTC
    movi  r4, '0' /* r4 = '0' */
    call  UART_PUTC
    br    FIM_PTS

DEZENAS_PTS:
    /* Como pontos sao multiplos de 10 (10..90), conta quantos 10 cabem */
    movi  r9, 0 /* r9 = contador de dezenas */
LOOP_DEZ:
    movi  r8, 10 /* r8 = 10 */
    blt   r16, r8, IMPRIME_DEZ /* se r16 < 10, terminou a divisao */
    subi  r16, r16, 10 /* subtrai 10 da pontuacao */
    addi  r9, r9, 1 /* incrementa digito das dezenas */
    br    LOOP_DEZ

IMPRIME_DEZ:
    addi  r4, r9, '0' /* r4 = digito das dezenas em ASCII */
    call  UART_PUTC
    movi  r4, '0' /* r4 = '0' (unidade sempre zero) */
    call  UART_PUTC

FIM_PTS:
    ldw   ra, 0(sp) /* restaura ra */
    ldw   r16, 4(sp) /* restaura r16 */
    addi  sp, sp, 8 /* fecha frame da pilha */
    ret

/* UART_PRINT_HEX: Imprime 1 digito hexadecimal (0..15) em r4 */
UART_PRINT_HEX:
    subi  sp, sp, 4 /* abre 4 bytes na pilha */
    stw   ra, 0(sp) /* salva ra */

    andi  r4, r4, 0xF /* garante r4 entre 0..15 */
    movia r8, TABELA_HEX_ASCII /* r8 = endereco base da tabela ASCII */
    add   r8, r8, r4 /* r8 = endereco de TABELA_HEX_ASCII[r4] */
    ldbu  r4, 0(r8) /* r4 = caractere ASCII correspondente */
    call  UART_PUTC

    ldw   ra, 0(sp) /* restaura ra */
    addi  sp, sp, 4 /* fecha frame da pilha */
    ret

/* UART_LOG_RODADA: Imprime status da rodada no terminal UART */
/* Entrada: r4 = rodada (1..10) | r5 = alvo | r6 = resposta SW | r7 = acerto (1/0) */
/*          8(sp) = 5o argumento (pontos se acerto, vidas se erro) */
UART_LOG_RODADA:
    ldw   r8, 8(sp) /* le o 5o argumento (pontos ou vidas) gravado em 8(sp) */
    subi  sp, sp, 24 /* abre 24 bytes na pilha (ra e r16..r20) */
    stw   ra, 0(sp) /* salva ra */
    stw   r16, 4(sp) /* salva r16 */
    stw   r17, 8(sp) /* salva r17 */
    stw   r18, 12(sp) /* salva r18 */
    stw   r19, 16(sp) /* salva r19 */
    stw   r20, 20(sp) /* salva r20 */

    mov   r16, r4 /* r16 = rodada */
    mov   r17, r5 /* r17 = alvo */
    mov   r18, r6 /* r18 = resposta */
    mov   r19, r7 /* r19 = flag acerto */
    mov   r20, r8 /* r20 = pontos ou vidas */

    movia r4, STR_RODADA /* r4 = ponteiro para "Rodada " */
    call  UART_PUTS
    mov   r4, r16 /* r4 = numero da rodada */
    call  UART_PRINT_2D

    movia r4, STR_ALVO /* r4 = ponteiro para " | Alvo: " */
    call  UART_PUTS
    mov   r4, r17 /* r4 = digito do alvo */
    call  UART_PRINT_HEX

    movia r4, STR_RESP /* r4 = ponteiro para " | Resposta: " */
    call  UART_PUTS
    mov   r4, r18 /* r4 = resposta do jogador */
    call  UART_PRINT_HEX

    beq   r19, r0, LOG_FOI_ERRO /* se flag acerto == 0, imprime log de erro */

    movia r4, STR_ACERTO /* r4 = ponteiro para " | ACERTO | Pontos: " */
    call  UART_PUTS
    mov   r4, r20 /* r4 = pontuacao atual */
    call  UART_PRINT_PONTOS
    br    LOG_QUEBRA

LOG_FOI_ERRO:
    movia r4, STR_ERRO /* r4 = ponteiro para " | ERRO | Vidas: " */
    call  UART_PUTS
    addi  r4, r20, '0' /* converte vidas restantes para ASCII */
    call  UART_PUTC

LOG_QUEBRA:
    movia r4, STR_NL /* r4 = ponteiro para "\n" */
    call  UART_PUTS

    ldw   ra, 0(sp) /* restaura ra */
    ldw   r16, 4(sp) /* restaura r16 */
    ldw   r17, 8(sp) /* restaura r17 */
    ldw   r18, 12(sp) /* restaura r18 */
    ldw   r19, 16(sp) /* restaura r19 */
    ldw   r20, 20(sp) /* restaura r20 */
    addi  sp, sp, 24 /* fecha frame da pilha */
    ret

/* UART_LOG_FIM: Imprime pontuacao final e sequencia de alvos sorteados */
/* Entrada: r4 = pontuacao final | r5 = endereco vetor HISTORICO | r6 = total de rodadas */
UART_LOG_FIM:
    subi  sp, sp, 16 /* abre 16 bytes na pilha (ra e r16..r18) */
    stw   ra, 0(sp) /* salva ra */
    stw   r16, 4(sp) /* salva r16 */
    stw   r17, 8(sp) /* salva r17 */
    stw   r18, 12(sp) /* salva r18 */

    mov   r16, r4 /* r16 = pontuacao final */
    mov   r17, r5 /* r17 = ponteiro historico */
    mov   r18, r6 /* r18 = quantidade de rodadas jogadas */

    movia r4, STR_FIM1 /* r4 = ponteiro para texto de fim de jogo */
    call  UART_PUTS
    mov   r4, r16 /* r4 = pontuacao final */
    call  UART_PRINT_PONTOS

    movia r4, STR_FIM2 /* r4 = ponteiro para " | Sequencia: " */
    call  UART_PUTS

LOOP_HIST:
    beq   r18, r0, FIM_LOG_FINAL /* se ja imprimiu todas as rodadas, sai */
    ldbu  r4, 0(r17) /* r4 = digito do historico na posicao atual */
    call  UART_PRINT_HEX
    addi  r17, r17, 1 /* avanca ponteiro no vetor HISTORICO */
    subi  r18, r18, 1 /* decrementa contador de rodadas */
    br    LOOP_HIST

FIM_LOG_FINAL:
    movia r4, STR_NL /* r4 = ponteiro para "\n" */
    call  UART_PUTS

    ldw   ra, 0(sp) /* restaura ra */
    ldw   r16, 4(sp) /* restaura r16 */
    ldw   r17, 8(sp) /* restaura r17 */
    ldw   r18, 12(sp) /* restaura r18 */
    addi  sp, sp, 16 /* fecha frame da pilha */
    ret