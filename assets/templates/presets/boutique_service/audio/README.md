# Pacote de Voz Neural Offline (R$ 0)

Coloque aqui até **15 arquivos `.mp3` curtos** (recomendado: ~30–40 KB cada, 24 kHz mono) para ativar a voz neural offline no Android (`MediaPlayer` via `MethodChannel`) e na Web (HTML5 `Audio`):

1. `welcome.mp3` — Boas-vindas ao abrir o painel
2. `new_booking.mp3` — Novo pedido online aguardando aprovação
3. `booking_approved.mp3` — Pedido aprovado com sucesso
4. `booking_completed.mp3` — Atendimento finalizado e lançado no caixa
5. `booking_cancelled.mp3` — Agendamento cancelado
6. `return_radar.mp3` — Alerta de clientes prontos para retorno
7. `briefing_ready.mp3` — Briefing pré-atendimento aberto
8. `voice_saved.mp3` — Nota pós-atendimento salva na ficha e no caixa
9. `day_summary.mp3` — Resumo do dia
10. `cashflow_ok.mp3` — Lançamento financeiro salvo
11. `slot_conflict.mp3` — Aviso de conflito de horário
12. `link_copied.mp3` — Link público `/#/agendar` copiado
13. `credits_low.mp3` — Aviso de créditos de IA baixos
14. `settings_saved.mp3` — Personalização salva
15. `alert_test.mp3` — Teste de som e alerta

> **Fallback seguro:** Enquanto os arquivos `.mp3` não forem adicionados, o app reproduz um sinal sonoro suave (Web Audio API / `SystemSound`) sem erros nem dependências pesadas.
