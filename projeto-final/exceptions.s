/* exceptions.s - Vetores de Reset e Excecao (IRQ 0: Timer | IRQ 1: Pushbuttons) */

.equ TIMER_STATUS, 0x10002000 /* registrador de status do Interval Timer */
.equ KEY_EDGE, 0x1000005C /* registrador Edgecapture dos botoes KEY */

.global FLAG_TICK
.global FLAG_INICIO
.global FLAG_PAUSA

.section .reset, "ax"
    movia r2, _start /* carrega endereco do ponto de entrada do programa */
    jmp   r2 /* salta para o inicio da execucao */

.section .exceptions, "ax"
.global RTI
RTI:
    /* Salva contexto minimo (registradores temporarios usados pela ISR) */
    subi  sp, sp, 20 /* abre 20 bytes na pilha */
    stw   et, 0(sp) /* salva exception temporary (et) */
    stw   ra, 4(sp) /* salva endereco de retorno (ra) */
    stw   r8, 8(sp) /* salva r8 */
    stw   r9, 12(sp) /* salva r9 */
    stw   r10, 16(sp) /* salva r10 */

    /* Confere se ha interrupcao de hardware pendente e recua ea */
    rdctl et, ipending /* le mascara de interrupcoes externas pendentes */
    beq   et, r0, FIM_RTI /* se nao for interrupcao de hardware, sai */
    subi  ea, ea, 4 /* recua ea em 4 bytes para reexecutar instrucao interrompida */

    /* --- IRQ 0: Interval Timer (bit 0) --- */
    andi  r8, et, 0x1 /* testa bit 0 de ipending (IRQ 0) */
    beq   r8, r0, VERIFICA_IRQ1 /* se IRQ 0 nao esta pendente, verifica botoes */

    movia r9, TIMER_STATUS /* r9 = endereco de status do timer */
    stwio r0, 0(r9) /* limpa bit TO (Timeout) reconhecendo a interrupcao */

    movia r9, FLAG_TICK /* r9 = endereco de FLAG_TICK */
    movi  r10, 1 /* r10 = 1 */
    stw   r10, 0(r9) /* sinaliza pulso de tempo ao loop principal */

VERIFICA_IRQ1:
    /* --- IRQ 1: Pushbuttons KEY1 e KEY2 (bit 1) --- */
    andi  r8, et, 0x2 /* testa bit 1 de ipending (IRQ 1) */
    beq   r8, r0, FIM_RTI /* se IRQ 1 nao esta pendente, encerra RTI */

    movia r9, KEY_EDGE /* r9 = endereco de Edgecapture dos botoes */
    ldwio r8, 0(r9) /* le quais botoes geraram borda de descida */
    stwio r8, 0(r9) /* limpa Edgecapture escrevendo 1 nos bits lidos */

    /* Testa KEY1 (bit 1 -> 0x2): Iniciar / Reiniciar */
    andi  r10, r8, 0x2 /* isola bit referente a KEY1 */
    beq   r10, r0, TESTA_KEY2 /* se KEY1 nao foi pressionado, testa KEY2 */
    movia r9, FLAG_INICIO /* r9 = endereco de FLAG_INICIO */
    movi  r10, 1 /* r10 = 1 */
    stw   r10, 0(r9) /* sinaliza pedido de inicio/reinicio */

TESTA_KEY2:
    /* Testa KEY2 (bit 2 -> 0x4): Pausar / Despausar */
    andi  r10, r8, 0x4 /* isola bit referente a KEY2 */
    beq   r10, r0, FIM_RTI /* se KEY2 nao foi pressionado, encerra */
    movia r9, FLAG_PAUSA /* r9 = endereco de FLAG_PAUSA */
    movi  r10, 1 /* r10 = 1 */
    stw   r10, 0(r9) /* sinaliza pedido de pausa/retomada */

FIM_RTI:
    ldw   et, 0(sp) /* restaura et */
    ldw   ra, 4(sp) /* restaura ra */
    ldw   r8, 8(sp) /* restaura r8 */
    ldw   r9, 12(sp) /* restaura r9 */
    ldw   r10, 16(sp) /* restaura r10 */
    addi  sp, sp, 20 /* fecha frame da pilha */
    eret /* retorna da excecao restaurando status a partir de estatus */