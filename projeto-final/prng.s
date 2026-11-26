# ==============================================================================
# prng.s - Sorteio de Digito Hexadecimal sem Repeticao Consecutiva
# ==============================================================================

.text
.global SORTEAR_DIGITO

# Entrada: r4 = contador livre | r5 = digito a evitar (0..15 ou -1)
# Saida:   r2 = novo digito (0..15)
SORTEAR_DIGITO:
    andi  r2, r4, 0xF           # Isola 4 bits (0..15)
    bne   r2, r5, FIM_SORTEIO   # Se diferente do anterior, aceita

    addi  r2, r2, 1             # Se repetiu, avanca +1 circularmente
    andi  r2, r2, 0xF

FIM_SORTEIO:
    ret