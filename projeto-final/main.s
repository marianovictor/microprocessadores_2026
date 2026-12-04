/* main.s - Fluxo Principal e Regras Completas do HexRush (50 MHz) */

.equ SW_BASE, 0x10000040 /* registrador das chaves deslizantes SW17..SW0 */
.equ KEY_MASK, 0x10000058 /* registrador Interruptmask dos botoes KEY */
.equ KEY_EDGE, 0x1000005C /* registrador Edgecapture dos botoes KEY */
.equ STACK_TOP, 0x007FFFFC /* topo da pilha na SDRAM */
.equ PERIODO_INICIAL, 50000000 /* 1,0 s @ 50 MHz (50.000.000 ciclos) */

/* Estados da maquina de estados do jogo */
.equ EST_ESPERA, 0 /* aguardando KEY1 para iniciar */
.equ EST_EM_JOGO, 1 /* partida em andamento */
.equ EST_PAUSADO, 2 /* partida pausada via KEY2 */
.equ EST_FIM, 3 /* partida encerrada (10 rodadas ou 0 vidas) */

.data
.align 2
.global FLAG_TICK
.global FLAG_INICIO
.global FLAG_PAUSA

/* Flags compartilhadas com a RTI */
FLAG_TICK:     .word 0 /* sinaliza 1 passo do timer */
FLAG_INICIO:   .word 0 /* sinaliza clique em KEY1 */
FLAG_PAUSA:    .word 0 /* sinaliza clique em KEY2 */

/* Variaveis de controle da partida */
ESTADO:        .word EST_ESPERA /* estado atual do jogo */
VIDAS:         .word 5 /* vidas restantes (inicia com 5) */
PONTOS:        .word 0 /* pontuacao acumulada (0..100) */
RODADA:        .word 0 /* numero da rodada atual (1..10) */
PERIODO_ATUAL: .word PERIODO_INICIAL /* periodo atual do timer em ciclos */
CONTADOR_RAND: .word 0 /* contador livre usado como semente do PRNG */

ALVO_ATUAL:    .word 0 /* digito hexadecimal alvo da rodada atual */
PROXIMO_ALVO:  .word 0 /* proximo digito alvo (exibido em LEDR) */
ALVO_POS:      .word 0 /* posicao do alvo nos displays (7..1, 0 = oculto) */
HISTORICO:     .skip 10 /* vetor com os 10 alvos sorteados na partida */

.text
.global _start
_start:
    movia sp, STACK_TOP /* inicializa ponteiro da pilha */

    /* Limpa todos os displays e LEDs na inicializacao */
    movi  r4, 0 /* resposta = 0 */
    movi  r5, 0 /* alvo = 0 */
    movi  r6, 0 /* posicao = 0 (oculta alvo) */
    call  ATUALIZA_HEX
    movi  r4, 0 /* 0 LEDs vermelhos */
    call  ATUALIZA_LEDR_UNARIO
    movi  r4, 0 /* 0 LEDs verdes */
    call  ATUALIZA_LEDG_VIDAS

    /* Configura periodo inicial do timer (sem disparar ainda) */
    movia r4, PERIODO_INICIAL /* r4 = 50.000.000 ciclos */
    call  TIMER_CONFIG

    /* Habilita interrupcoes apenas para KEY1 (bit 1) e KEY2 (bit 2) */
    movia r8, KEY_EDGE /* r8 = endereco de Edgecapture */
    movi  r9, 0xF /* mascara para limpar todas as bordas pendentes */
    stwio r9, 0(r8) /* limpa Edgecapture */
    movia r8, KEY_MASK /* r8 = endereco de Interruptmask */
    movi  r9, 0x6 /* 0b0110 -> habilita KEY1 e KEY2 */
    stwio r9, 0(r8) /* grava mascara de interrupcao dos botoes */

    /* Habilita IRQ 0 (Timer) e IRQ 1 (KEY) no processador Nios II */
    movi  r8, 0x3 /* 0b0011 -> bits 0 e 1 de ienable */
    wrctl ienable, r8 /* habilita IRQ 0 e IRQ 1 */
    movi  r8, 0x1 /* bit PIE = 1 */
    wrctl status, r8 /* habilita interrupcoes globais no processador */

LOOP_MAIN:
    /* Incrementa contador livre para entropia do sorteio */
    movia r8, CONTADOR_RAND /* r8 = endereco de CONTADOR_RAND */
    ldw   r9, 0(r8) /* le valor atual */
    addi  r9, r9, 1 /* incrementa contador */
    stw   r9, 0(r8) /* salva novo valor */

    /* 1. Le SW[17:14] continuamente e atualiza HEX0 e posicao do alvo */
    movia r8, SW_BASE /* r8 = endereco das chaves SW */
    ldwio r16, 0(r8) /* le estado das 18 chaves */
    srli  r16, r16, 14 /* desloca SW[17:14] para os bits [3:0] */
    andi  r16, r16, 0xF /* r16 = digito hexadecimal selecionado pelo jogador */

    mov   r4, r16 /* 1o arg: digito do jogador (HEX0) */
    movia r8, ALVO_ATUAL /* r8 = endereco de ALVO_ATUAL */
    ldw   r5, 0(r8) /* 2o arg: digito alvo */
    movia r8, ALVO_POS /* r8 = endereco de ALVO_POS */
    ldw   r6, 0(r8) /* 3o arg: posicao atual do alvo (7..1 ou 0) */
    call  ATUALIZA_HEX

    /* 2. Trata clique em KEY1 (Iniciar / Reiniciar) */
    movia r8, FLAG_INICIO /* r8 = endereco de FLAG_INICIO */
    ldw   r9, 0(r8) /* le flag */
    beq   r9, r0, CHECA_PAUSA /* se nao houve clique em KEY1, verifica pausa */
    stw   r0, 0(r8) /* consome FLAG_INICIO */
    call  INICIAR_PARTIDA
    br    LOOP_MAIN

CHECA_PAUSA:
    /* 3. Trata clique em KEY2 (Pausar / Despausar) */
    movia r8, FLAG_PAUSA /* r8 = endereco de FLAG_PAUSA */
    ldw   r9, 0(r8) /* le flag */
    beq   r9, r0, CHECA_JOGO /* se nao houve clique em KEY2, segue */
    stw   r0, 0(r8) /* consome FLAG_PAUSA */
    call  ALTERNAR_PAUSA

CHECA_JOGO:
    /* So processa regras da rodada se estiver em EST_EM_JOGO */
    movia r8, ESTADO /* r8 = endereco de ESTADO */
    ldw   r9, 0(r8) /* le estado atual */
    movi  r10, EST_EM_JOGO /* r10 = 1 */
    bne   r9, r10, LOOP_MAIN /* se em espera, pausado ou fim, volta ao inicio */

    /* 4. Verifica ACERTO imediato (SW[17:14] == ALVO_ATUAL) */
    movia r8, ALVO_ATUAL /* r8 = endereco de ALVO_ATUAL */
    ldw   r9, 0(r8) /* r9 = alvo atual */
    bne   r16, r9, CHECA_TIMER /* se jogador ainda nao acertou, checa timer */

    mov   r4, r16 /* r4 = resposta correta do jogador */
    call  PROCESSAR_ACERTO
    br    LOOP_MAIN

CHECA_TIMER:
    /* 5. Verifica pulso do Interval Timer (FLAG_TICK) */
    movia r8, FLAG_TICK /* r8 = endereco de FLAG_TICK */
    ldw   r9, 0(r8) /* le flag de tick */
    beq   r9, r0, LOOP_MAIN /* se nao houve estouro de tempo, volta ao loop */
    stw   r0, 0(r8) /* consome FLAG_TICK */

    /* Desloca o alvo uma casa para a direita (HEX7 -> HEX1) */
    movia r8, ALVO_POS /* r8 = endereco de ALVO_POS */
    ldw   r9, 0(r8) /* le posicao atual */
    subi  r9, r9, 1 /* avanca alvo para a direita */
    bgt   r9, r0, ATUALIZA_POS /* se pos > 0, ainda ha tempo na rodada */

    /* Posicao chegou a 0: tempo esgotado (ERRO) */
    mov   r4, r16 /* r4 = ultima resposta lida nas chaves */
    call  PROCESSAR_ERRO
    br    LOOP_MAIN

ATUALIZA_POS:
    stw   r9, 0(r8) /* salva nova posicao do alvo */
    br    LOOP_MAIN

/* INICIAR_PARTIDA: Reseta variaveis e comeca a primeira rodada */
INICIAR_PARTIDA:
    subi  sp, sp, 4 /* abre 4 bytes na pilha */
    stw   ra, 0(sp) /* salva ra */

    movia r8, VIDAS /* r8 = endereco de VIDAS */
    movi  r9, 5 /* inicia com 5 vidas */
    stw   r9, 0(r8)
    movi  r4, 5 /* acende 5 LEDs verdes */
    call  ATUALIZA_LEDG_VIDAS

    movia r8, PONTOS /* r8 = endereco de PONTOS */
    stw   r0, 0(r8) /* zera pontuacao */

    movia r8, RODADA /* r8 = endereco de RODADA */
    stw   r0, 0(r8) /* zera contador de rodadas */

    movia r8, PERIODO_ATUAL /* r8 = endereco de PERIODO_ATUAL */
    movia r9, PERIODO_INICIAL /* restaura periodo inicial de 1,0 s */
    stw   r9, 0(r8)

    /* Sorteia o primeiro alvo inicial antes de chamar NOVA_RODADA */
    movia r8, CONTADOR_RAND /* r8 = endereco da semente */
    ldw   r4, 0(r8) /* 1o arg: contador livre */
    movi  r5, -1 /* 2o arg: nenhum digito a evitar */
    call  SORTEAR_DIGITO
    movia r8, PROXIMO_ALVO /* r8 = endereco de PROXIMO_ALVO */
    stw   r2, 0(r8) /* salva digito sorteado */

    call  NOVA_RODADA /* promove PROXIMO_ALVO para ALVO_ATUAL e inicia rodada 1 */

    movia r8, ESTADO /* r8 = endereco de ESTADO */
    movi  r9, EST_EM_JOGO /* muda estado para em jogo */
    stw   r9, 0(r8)

    ldw   ra, 0(sp) /* restaura ra */
    addi  sp, sp, 4 /* fecha frame da pilha */
    ret

/* PROCESSAR_ACERTO: Soma pontos, envia log UART, acelera timer e avanca */
/* Entrada: r4 = resposta do jogador */
PROCESSAR_ACERTO:
    subi  sp, sp, 12 /* abre 12 bytes na pilha (ra, r16 e 5o arg na base) */
    stw   ra, 0(sp) /* salva ra */
    stw   r16, 4(sp) /* salva r16 */

    mov   r16, r4 /* preserva resposta do jogador em r16 */

    /* Soma +10 pontos */
    movia r8, PONTOS /* r8 = endereco de PONTOS */
    ldw   r9, 0(r8) /* le pontuacao atual */
    addi  r9, r9, 10 /* incrementa 10 pontos */
    stw   r9, 0(r8) /* salva nova pontuacao */

    /* Envia log da rodada via UART */
    stw   r9, 8(sp) /* 5o arg na pilha: pontuacao atual */
    movia r8, RODADA /* r8 = endereco de RODADA */
    ldw   r4, 0(r8) /* 1o arg: rodada */
    movia r8, ALVO_ATUAL /* r8 = endereco de ALVO_ATUAL */
    ldw   r5, 0(r8) /* 2o arg: alvo */
    mov   r6, r16 /* 3o arg: resposta */
    movi  r7, 1 /* 4o arg: flag acerto = 1 */
    call  UART_LOG_RODADA

    /* Acelera o Interval Timer em ~12,5% */
    movia r8, PERIODO_ATUAL /* r8 = endereco de PERIODO_ATUAL */
    ldw   r4, 0(r8) /* r4 = periodo atual */
    call  TIMER_ACELERAR
    movia r8, PERIODO_ATUAL /* r8 = endereco de PERIODO_ATUAL */
    stw   r2, 0(r8) /* salva novo periodo reduzido */

    /* Verifica se completou as 10 rodadas */
    movia r8, RODADA /* r8 = endereco de RODADA */
    ldw   r9, 0(r8) /* le rodada atual */
    movi  r10, 10 /* limite de 10 rodadas */
    bge   r9, r10, ENCERRAR_PARTIDA /* se rodada >= 10, finaliza jogo */

    call  NOVA_RODADA
    br    FIM_ACERTO

ENCERRAR_PARTIDA:
    call  FINALIZAR_JOGO

FIM_ACERTO:
    ldw   ra, 0(sp) /* restaura ra */
    ldw   r16, 4(sp) /* restaura r16 */
    addi  sp, sp, 12 /* fecha frame da pilha */
    ret

/* PROCESSAR_ERRO: Desconta vida, atualiza LEDG, envia log UART e verifica fim */
/* Entrada: r4 = resposta do jogador */
PROCESSAR_ERRO:
    subi  sp, sp, 12 /* abre 12 bytes na pilha (ra, r16 e 5o arg na base) */
    stw   ra, 0(sp) /* salva ra */
    stw   r16, 4(sp) /* salva r16 */

    mov   r16, r4 /* preserva resposta em r16 */

    /* Decrementa 1 vida e atualiza LEDs verdes */
    movia r8, VIDAS /* r8 = endereco de VIDAS */
    ldw   r9, 0(r8) /* le vidas atuais */
    subi  r9, r9, 1 /* desconta 1 vida */
    stw   r9, 0(r8) /* salva vidas restantes */

    mov   r4, r9 /* r4 = vidas restantes */
    call  ATUALIZA_LEDG_VIDAS

    /* Envia log de erro via UART */
    movia r8, VIDAS /* r8 = endereco de VIDAS */
    ldw   r9, 0(r8) /* le vidas restantes */
    stw   r9, 8(sp) /* 5o arg na pilha: vidas restantes */
    movia r8, RODADA /* r8 = endereco de RODADA */
    ldw   r4, 0(r8) /* 1o arg: rodada */
    movia r8, ALVO_ATUAL /* r8 = endereco de ALVO_ATUAL */
    ldw   r5, 0(r8) /* 2o arg: alvo */
    mov   r6, r16 /* 3o arg: resposta */
    movi  r7, 0 /* 4o arg: flag acerto = 0 (erro) */
    call  UART_LOG_RODADA

    /* Verifica derrota por falta de vidas */
    movia r8, VIDAS /* r8 = endereco de VIDAS */
    ldw   r9, 0(r8) /* le vidas restantes */
    beq   r9, r0, ENCERRAR_ERRO /* se vidas == 0, fim de jogo */

    /* Verifica se era a 10a rodada */
    movia r8, RODADA /* r8 = endereco de RODADA */
    ldw   r9, 0(r8) /* le rodada atual */
    movi  r10, 10 /* limite de 10 rodadas */
    bge   r9, r10, ENCERRAR_ERRO /* se rodada >= 10, fim de jogo */

    call  NOVA_RODADA
    br    FIM_ERRO

ENCERRAR_ERRO:
    call  FINALIZAR_JOGO

FIM_ERRO:
    ldw   ra, 0(sp) /* restaura ra */
    ldw   r16, 4(sp) /* restaura r16 */
    addi  sp, sp, 12 /* fecha frame da pilha */
    ret

/* NOVA_RODADA: Avanca rodada, atualiza alvo/historico e dispara timer */
NOVA_RODADA:
    subi  sp, sp, 4 /* abre 4 bytes na pilha */
    stw   ra, 0(sp) /* salva ra */

    /* Incrementa numero da rodada (1..10) */
    movia r8, RODADA /* r8 = endereco de RODADA */
    ldw   r9, 0(r8) /* le rodada anterior */
    addi  r9, r9, 1 /* r9 = nova rodada */
    stw   r9, 0(r8)

    /* Promove PROXIMO_ALVO para ALVO_ATUAL e posiciona em HEX7 (pos = 7) */
    movia r8, PROXIMO_ALVO /* r8 = endereco de PROXIMO_ALVO */
    ldw   r10, 0(r8) /* r10 = digito do novo alvo */
    movia r8, ALVO_ATUAL /* r8 = endereco de ALVO_ATUAL */
    stw   r10, 0(r8)

    movia r8, ALVO_POS /* r8 = endereco de ALVO_POS */
    movi  r11, 7 /* inicia deslocamento no display mais a esquerda (HEX7) */
    stw   r11, 0(r8)

    /* Grava alvo atual no vetor HISTORICO[rodada - 1] */
    subi  r9, r9, 1 /* r9 = indice base-zero (0..9) */
    movia r8, HISTORICO /* r8 = endereco base de HISTORICO */
    add   r8, r8, r9 /* r8 = &HISTORICO[rodada - 1] */
    stb   r10, 0(r8) /* armazena byte do alvo */

    /* Sorteia proximo alvo (diferente de r10) e exibe nos LEDs vermelhos */
    movia r8, CONTADOR_RAND /* r8 = endereco da semente */
    ldw   r4, 0(r8) /* 1o arg: contador livre */
    mov   r5, r10 /* 2o arg: alvo atual (evita repeticao) */
    call  SORTEAR_DIGITO
    movia r8, PROXIMO_ALVO /* r8 = endereco de PROXIMO_ALVO */
    stw   r2, 0(r8) /* salva proximo alvo */

    mov   r4, r2 /* r4 = proximo alvo */
    call  ATUALIZA_LEDR_UNARIO /* mostra dica unaria nos LEDs vermelhos */

    /* Reconfigura e dispara o Interval Timer com PERIODO_ATUAL */
    movia r8, PERIODO_ATUAL /* r8 = endereco de PERIODO_ATUAL */
    ldw   r4, 0(r8) /* r4 = periodo em ciclos */
    call  TIMER_CONFIG
    call  TIMER_START

    movia r8, FLAG_TICK /* r8 = endereco de FLAG_TICK */
    stw   r0, 0(r8) /* limpa qualquer tick residual */

    ldw   ra, 0(sp) /* restaura ra */
    addi  sp, sp, 4 /* fecha frame da pilha */
    ret

/* FINALIZAR_JOGO: Para o timer, apaga alvo/LEDR e imprime resumo na UART */
FINALIZAR_JOGO:
    subi  sp, sp, 4 /* abre 4 bytes na pilha */
    stw   ra, 0(sp) /* salva ra */

    call  TIMER_STOP /* congela contagem do timer */

    movia r8, ESTADO /* r8 = endereco de ESTADO */
    movi  r9, EST_FIM /* muda estado para fim de jogo */
    stw   r9, 0(r8)

    movia r8, ALVO_POS /* r8 = endereco de ALVO_POS */
    stw   r0, 0(r8) /* pos = 0 oculta o alvo nos displays */
    movi  r4, 0 /* apaga LEDs vermelhos */
    call  ATUALIZA_LEDR_UNARIO

    /* Imprime pontuacao final e sequencia sorteada no terminal JTAG UART */
    movia r8, PONTOS /* r8 = endereco de PONTOS */
    ldw   r4, 0(r8) /* 1o arg: pontuacao final */
    movia r5, HISTORICO /* 2o arg: ponteiro para vetor HISTORICO */
    movia r8, RODADA /* r8 = endereco de RODADA */
    ldw   r6, 0(r8) /* 3o arg: total de rodadas jogadas */
    call  UART_LOG_FIM

    ldw   ra, 0(sp) /* restaura ra */
    addi  sp, sp, 4 /* fecha frame da pilha */
    ret

/* ALTERNAR_PAUSA: Alterna entre EST_EM_JOGO e EST_PAUSADO via KEY2 */
ALTERNAR_PAUSA:
    subi  sp, sp, 4 /* abre 4 bytes na pilha */
    stw   ra, 0(sp) /* salva ra */

    movia r8, ESTADO /* r8 = endereco de ESTADO */
    ldw   r9, 0(r8) /* le estado atual */

    movi  r10, EST_EM_JOGO /* verifica se esta jogando */
    beq   r9, r10, PAUSAR_JOGO

    movi  r10, EST_PAUSADO /* verifica se esta pausado */
    beq   r9, r10, RETOMAR_JOGO
    br    FIM_PAUSA /* ignora KEY2 se estiver em espera ou fim */

PAUSAR_JOGO:
    movi  r9, EST_PAUSADO /* muda estado para pausado */
    stw   r9, 0(r8)
    call  TIMER_STOP /* congela timer durante a pausa */
    br    FIM_PAUSA

RETOMAR_JOGO:
    movi  r9, EST_EM_JOGO /* volta estado para em jogo */
    stw   r9, 0(r8)
    call  TIMER_START /* retoma contagem do timer */

FIM_PAUSA:
    ldw   ra, 0(sp) /* restaura ra */
    addi  sp, sp, 4 /* fecha frame da pilha */
    ret

.end