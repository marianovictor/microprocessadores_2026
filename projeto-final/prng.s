/* prng.s - Sorteio de Digito Hexadecimal sem Repeticao Consecutiva */

.text
.global SORTEAR_DIGITO

/* SORTEAR_DIGITO: Gera numero pseudoaleatorio entre 0..15 diferente de r5 */
/* Entrada: r4 = contador livre | r5 = digito a evitar (0..15 ou -1) */
/* Saida:   r2 = novo digito (0..15) */
SORTEAR_DIGITO:
    andi  r2, r4, 0xF /* isola os 4 bits menos significativos (0..15) */
    bne   r2, r5, FIM_SORTEIO /* se diferente do alvo anterior, aceita */

    addi  r2, r2, 1 /* se repetiu, soma +1 circularmente */
    andi  r2, r2, 0xF /* garante resultado dentro de 0..15 */

FIM_SORTEIO:
    ret