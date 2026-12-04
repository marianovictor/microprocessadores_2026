/* display.s - Controle de HEX7..HEX0, LEDR (unario) e LEDG (vidas) */

.equ HEX3_0_BASE, 0x10000020 /* registrador dos displays HEX3..HEX0 */
.equ HEX7_4_BASE, 0x10000030 /* registrador dos displays HEX7..HEX4 */
.equ LEDR_BASE, 0x10000000 /* registrador dos 18 LEDs vermelhos (LEDR17..0) */
.equ LEDG_BASE, 0x10000010 /* registrador dos 9 LEDs verdes (LEDG8..0) */

.data
/* Tabela de decodificacao 7-segmentos (catodo comum, 1 = segmento aceso) */
TABELA_7SEG:
    .byte 0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07 /* 0..7 */
    .byte 0x7F, 0x6F, 0x77, 0x7C, 0x39, 0x5E, 0x79, 0x71 /* 8..F */

.text
.global ATUALIZA_HEX
.global ATUALIZA_LEDR_UNARIO
.global ATUALIZA_LEDG_VIDAS

/* ATUALIZA_HEX: Mostra resposta do jogador em HEX0 e alvo na posicao r6 */
/* Entrada: r4 = valor SW (0..15) | r5 = alvo atual (0..15) | r6 = posicao (7..1 ou 0) */
ATUALIZA_HEX:
    movia r8, TABELA_7SEG /* r8 = endereco base da tabela 7-segmentos */

    /* Codigo 7-seg do jogador (HEX0) */
    andi  r4, r4, 0xF /* mascara valor do jogador entre 0..15 */
    add   r9, r8, r4 /* r9 = endereco de TABELA_7SEG[r4] */
    ldbu  r10, 0(r9) /* r10 = padrao 7-seg de HEX0 (acumula HEX3..HEX0) */

    /* Codigo 7-seg do alvo */
    andi  r5, r5, 0xF /* mascara valor do alvo entre 0..15 */
    add   r9, r8, r5 /* r9 = endereco de TABELA_7SEG[r5] */
    ldbu  r11, 0(r9) /* r11 = padrao 7-seg do digito alvo */

    movi  r12, 0 /* r12 = acumulador de HEX7..HEX4 (inicia apagado) */
    beq   r6, r0, ESCREVE_HEX /* se pos == 0 (espera/fim), deixa apenas HEX0 aceso */

    movi  r13, 4 /* limite entre banco baixo (HEX1..3) e alto (HEX4..7) */
    bge   r6, r13, ALVO_ALTO /* se pos >= 4, posiciona alvo em HEX4..HEX7 */

    /* Posicoes 1, 2 ou 3 (HEX1..HEX3) */
    slli  r14, r6, 3 /* r14 = deslocamento em bits (pos * 8) */
    sll   r15, r11, r14 /* alinha byte do alvo no display correspondente */
    or    r10, r10, r15 /* combina alvo com HEX0 no registrador HEX3..HEX0 */
    br    ESCREVE_HEX

ALVO_ALTO:
    /* Posicoes 4, 5, 6 ou 7 (HEX4..HEX7) */
    subi  r14, r6, 4 /* r14 = indice relativo no banco alto (0..3) */
    slli  r14, r14, 3 /* r14 = deslocamento em bits ((pos - 4) * 8) */
    sll   r12, r11, r14 /* alinha byte do alvo no registrador HEX7..HEX4 */

ESCREVE_HEX:
    movia r8, HEX3_0_BASE /* r8 = endereco de HEX3_0 */
    stwio r10, 0(r8) /* atualiza displays HEX3..HEX0 */
    movia r8, HEX7_4_BASE /* r8 = endereco de HEX7_4 */
    stwio r12, 0(r8) /* atualiza displays HEX7..HEX4 */
    ret

/* ATUALIZA_LEDR_UNARIO: Acende r4 LEDs vermelhos em escala unaria (barra) */
/* Entrada: r4 = proximo alvo (0..15) */
ATUALIZA_LEDR_UNARIO:
    andi  r4, r4, 0xF /* garante valor entre 0..15 */
    movi  r8, 1 /* r8 = 1 para gerar mascara de bits */
    sll   r8, r8, r4 /* r8 = 1 << n */
    subi  r8, r8, 1 /* r8 = (1 << n) - 1 (acende os n LEDs menos significativos) */
    movia r9, LEDR_BASE /* r9 = endereco de LEDR */
    stwio r8, 0(r9) /* escreve barra unaria nos LEDs vermelhos */
    ret

/* ATUALIZA_LEDG_VIDAS: Acende r4 LEDs verdes representando as vidas restantes */
/* Entrada: r4 = vidas (0..5) */
ATUALIZA_LEDG_VIDAS:
    movi  r8, 1 /* r8 = 1 para gerar mascara de bits */
    sll   r8, r8, r4 /* r8 = 1 << vidas */
    subi  r8, r8, 1 /* r8 = (1 << vidas) - 1 (ex: 5 vidas -> 0x1F) */
    movia r9, LEDG_BASE /* r9 = endereco de LEDG */
    stwio r8, 0(r9) /* atualiza LEDs verdes de vidas */
    ret