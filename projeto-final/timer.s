/* timer.s - Driver do Interval Timer (50 MHz) */

.equ TIMER_BASE, 0x10002000 /* endereco base do Interval Timer */
.equ PERIODO_MIN, 10000000 /* piso minimo de 0,2 s @ 50 MHz (10.000.000 ciclos) */

.text
.global TIMER_CONFIG
.global TIMER_START
.global TIMER_STOP
.global TIMER_ACELERAR

/* TIMER_CONFIG: Carrega periodo de 32 bits nos registradores periodl e periodh */
/* Entrada: r4 = periodo em ciclos (ex: 50000000 para 1,0 s) */
TIMER_CONFIG:
    movia r8, TIMER_BASE /* r8 = endereco base do timer */
    stwio r0, 0(r8) /* zera registrador status (limpa bit TO) */

    andi  r9, r4, 0xFFFF /* isola os 16 bits inferiores do periodo */
    stwio r9, 8(r8) /* grava em periodl (offset +8) */

    srli  r9, r4, 16 /* desloca os 16 bits superiores para baixo */
    stwio r9, 12(r8) /* grava em periodh (offset +12) */
    ret

/* TIMER_START: Inicia contagem continua com interrupcao habilitada */
TIMER_START:
    movia r8, TIMER_BASE /* r8 = endereco base do timer */
    movi  r9, 0x7 /* 0b0111 -> ITO=1, CONT=1, START=1 */
    stwio r9, 4(r8) /* grava no registrador control (offset +4) */
    ret

/* TIMER_STOP: Interrompe a contagem mantendo configuracao de interrupcao */
TIMER_STOP:
    movia r8, TIMER_BASE /* r8 = endereco base do timer */
    movi  r9, 0xB /* 0b1011 -> ITO=1, CONT=1, STOP=1 */
    stwio r9, 4(r8) /* grava no registrador control (offset +4) */
    ret

/* TIMER_ACELERAR: Reduz o periodo atual em ~12,5% (T - T/8) ate o limite minimo */
/* Entrada: r4 = periodo atual | Saida: r2 = novo periodo (>= 0,2 s) */
TIMER_ACELERAR:
    srli  r8, r4, 3 /* r8 = T >> 3 (divide periodo por 8 = 12,5%) */
    sub   r2, r4, r8 /* r2 = T - (T >> 3) */

    movia r9, PERIODO_MIN /* r9 = limite minimo (10.000.000 ciclos) */
    bgeu  r2, r9, FIM_ACELERA /* se novo periodo >= 0,2 s, mantem valor */
    mov   r2, r9 /* caso contrario, trava no piso minimo de 0,2 s */
FIM_ACELERA:
    ret