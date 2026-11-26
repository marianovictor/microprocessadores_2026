# ==============================================================================
# display.s - Controle de HEX7..HEX0, LEDR (unario) e LEDG (vidas)
# ==============================================================================

.equ HEX3_0_BASE, 0x10000020
.equ HEX7_4_BASE, 0x10000030
.equ LEDR_BASE,   0x10000000
.equ LEDG_BASE,   0x10000010

.data
TABELA_7SEG:
    .byte 0x3F, 0x06, 0x5B, 0x4F, 0x66, 0x6D, 0x7D, 0x07
    .byte 0x7F, 0x6F, 0x77, 0x7C, 0x39, 0x5E, 0x79, 0x71

.text
.global ATUALIZA_HEX
.global ATUALIZA_LEDR_UNARIO
.global ATUALIZA_LEDG_VIDAS

# r4 = valor SW (0..15) | r5 = alvo atual (0..15) | r6 = posicao (7..1 ou 0)
ATUALIZA_HEX:
    movia r8, TABELA_7SEG

    # Codigo 7-seg do jogador (HEX0)
    andi  r4, r4, 0xF
    add   r9, r8, r4
    ldbu  r10, 0(r9)            # r10 acumula HEX3..HEX0

    # Codigo 7-seg do alvo
    andi  r5, r5, 0xF
    add   r9, r8, r5
    ldbu  r11, 0(r9)            # r11 = desenho do alvo

    movi  r12, 0                # r12 acumula HEX7..HEX4
    beq   r6, r0, ESCREVE_HEX   # Se pos == 0, deixa apenas HEX0 aceso

    movi  r13, 4
    bge   r6, r13, ALVO_ALTO

    # Posicoes 1, 2 ou 3 (HEX1..HEX3)
    slli  r14, r6, 3            # pos * 8 bits
    sll   r15, r11, r14
    or    r10, r10, r15
    br    ESCREVE_HEX

ALVO_ALTO:
    # Posicoes 4, 5, 6 ou 7 (HEX4..HEX7)
    subi  r14, r6, 4
    slli  r14, r14, 3           # (pos - 4) * 8 bits
    sll   r12, r11, r14

ESCREVE_HEX:
    movia r8, HEX3_0_BASE
    stwio r10, 0(r8)
    movia r8, HEX7_4_BASE
    stwio r12, 0(r8)
    ret

# r4 = proximo alvo (0..15) -> acende r4 LEDs vermelhos
ATUALIZA_LEDR_UNARIO:
    andi  r4, r4, 0xF
    movi  r8, 1
    sll   r8, r8, r4            # 1 << n
    subi  r8, r8, 1             # (1 << n) - 1
    movia r9, LEDR_BASE
    stwio r8, 0(r9)
    ret

# r4 = vidas (0..5) -> acende r4 LEDs verdes
ATUALIZA_LEDG_VIDAS:
    movi  r8, 1
    sll   r8, r8, r4
    subi  r8, r8, 1             # 5 -> 0x1F
    movia r9, LEDG_BASE
    stwio r8, 0(r9)
    ret