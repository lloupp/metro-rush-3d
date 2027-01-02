# Polish de gameplay — Metro Rush 3D

> Estado: **não implementado** (apenas o plano). Base: v1.2.1 publicado.
> Regra: medir antes de mexer. Cada item tem critério de aceite.

## Diagnóstico atual (do que já vimos)

| Sistema | Problema observado |
|---|---|
| Pulo | Janela de pulo sobre flycar/barrier é o ponto mais difícil do jogo (fez 3 iterações) |
| Troca de pista | `LANE_LERP=14` — pista intermediária pode colidir com obstáculo |
| Rolagem | `ROLL_TIME=0.75s` fixo; sem feedback de "rolando" além do squash |
| Velocidade | Rampa `SPEED_RAMP=0.007` — sensação de aceleração é fraca no início |
| Feedback | Sem som de quase-acertar, sem "quase!" no HUD, power-ups sem pré-aviso de expiração |

## Ordem de polimento (core loop primeiro)

### 1. Pulo (crítico)
- [ ] Pulo de **meio-ar** (1 pulo extra, como Mario): `jump()` permitido 1x no ar
- [ ] **Coyote time** 0,12s (pular logo após sair do teto da rampa não falha)
- [ ] Ápice do pulo visível: squash & stretch no boneco (já existe escala Y, ampliar)
- **Aceite:** flycar/barrier batidos com erro de ±0,4s (antes ±0,2s)

### 2. Troca de pista (crítico)
- [ ] `LANE_LERP` 14 → 18 (troca mais responsiva)
- [ ] Inclinação visual maior na troca (feedback de "girou")
- [ ] Colisão só dispara se `position.x` dentro de ±0,3m da pista (evita morte "fantasma" na transição)
- **Aceite:** 0 mortes em pista vizinha durante a transição

### 3. Rolagem
- [ ] Rolagem no ar = queda rápida (já existe) + **pulo ao rolar** (pulo cancelável)
- [ ] Som de "quase" ao passar por baixo de uma viga (feedback)
- **Aceite:** viga batida sem rolar = morte clara; com rolar = passa sempre

### 4. Sensação de velocidade
- [ ] Rampa de velocidade: `BASE 9 → 11 m/s` nos primeiros 100m (partida mais viva)
- [ ] FOV +8 (já existe +10) + vento (partículas de poeira atrás do boneco)
- [ ] Screen shake menor no pulo (só em batida)
- **Aceite:** sensação de aceleração nos 10 primeiros segundos

### 5. Juice / feedback
- [ ] "QUASE!" no HUD quando passa por obstáculo a <1m (sem morrer)
- [ ] Power-up expira com aviso (barra pisca 1s antes)
- [ ] Moeda coletada: +1 ponto visual no boneco (já existe popup +N)
- **Aceite:** jogador percebe o "quase" sem olhar a pontuação

## Não fazer (scope creep)
- Sem multiplayer, sem novo personagem, sem nova cidade — polimento é **feel**, não conteúdo
- Sem mudar `SPEED_RAMP`/`MAX_SPEED` sem testar (afeta o autopilot do demo)

## Próximo passo
Implementar **1 → 2** primeiro (pulo + pista), rodar o probe headless e exportar.
