# Plano de Desenvolvimento — Whisper Agcreation AI

> Complementa o CLAUDE.md (fonte de verdade). Este documento define **como** executar o roadmap, na ordem certa, partindo do zero (Xcode ainda não instalado).

---

## Etapa 0 — Setup do ambiente (½ dia)

1. **Instalar Xcode 26** pela Mac App Store (ou developer.apple.com). ~15 GB; abrir uma vez para instalar componentes adicionais.
2. Verificar no Terminal:
   ```bash
   xcode-select -p        # deve apontar para /Applications/Xcode.app
   xcodebuild -version    # Xcode 26.x
   ```
3. **Conta Apple ID** em Xcode → Settings → Accounts (assinatura local "Sign to Run Locally" basta; conta paga só se for distribuir).
4. **Git**: criar o repo `github.com/alexbullgomes/whisper-agcreation-ai` vazio (o primeiro commit só acontece no fim da Fase 1, regra §11).

### Criar o projeto (guiado, ~10 min)

1. Xcode → New Project → **macOS → App**.
2. Product Name: `WhisperAgcreationAI` · Bundle ID: `com.agcreation.whisperai` · Interface: SwiftUI · Language: Swift · Testing: XCTest.
3. Salvar dentro desta pasta (`Whisper AI Agcreation/`).
4. Target → General → Minimum Deployment: **macOS 26**.
5. Build Settings → Swift Language Version: **6** (strict concurrency já vem ativado).
6. Info.plist: adicionar `LSUIElement = YES` (app sem Dock).
7. Signing & Capabilities: App Sandbox ativado + **User Selected File → Read/Write**.
8. SPM (File → Add Package Dependencies):
   - `https://github.com/argmaxinc/WhisperKit`
   - `https://github.com/sindresorhus/KeyboardShortcuts`
   - *Nada além dessas duas (regra §3).*

---

## Ordem de execução — as 5 fases

A ordem do roadmap está correta e não deve ser alterada: UI primeiro (valida o visual sem risco técnico), depois o núcleo de transcrição (maior risco), depois os modos em ordem crescente de complexidade de permissões/áudio.

### Fase 1 — Esqueleto (1–2 dias)
| Passo | Entrega |
|---|---|
| 1.1 | Estrutura de pastas do §5 + `WhisperAgcreationAIApp.swift` com `MenuBarExtra(.window)` |
| 1.2 | `AppState.swift` (`@Observable`, enum `.idle/.recordingMeeting/.dictating/.processing`) |
| 1.3 | `MenuBarIcon.swift` — `waveform` com 3 estados dirigidos pelo AppState |
| 1.4 | Componentes glass: `GlassCard`, `GlassButton`, `AudioLevelBar` (dados mock) |
| 1.5 | `ControlPanelView.swift` — layout completo do §8, tudo mock |
| ✅ | App abre na menu bar, popover fiel ao Control Center, zero funcionalidade. **Commit inicial.** |

**Risco:** APIs `.glassEffect()`/`GlassEffectContainer` são novas — validar cedo num playground se o visual bate com a referência.

### Fase 2 — Transcrição core (3–5 dias) ⚠️ maior risco do projeto
| Passo | Entrega |
|---|---|
| 2.1 | `ModelManager` — download do `large-v3-turbo` (~1,5 GB) com progresso na UI; cache em Application Support |
| 2.2 | `TranscriptionEngine` (actor) — único ponto de contato com WhisperKit; carregar/descarregar modelo |
| 2.3 | `MicCaptureService` (actor, AVAudioEngine) — pedir permissão de mic no 1º uso; converter para 16 kHz mono Float32 (formato do Whisper) |
| 2.4 | Streaming: buffer de áudio → janelas de transcrição → texto aparecendo no popover |
| 2.5 | Testes: `TranscriptionEngineTests` com fixture de áudio curto |
| ✅ | Falar no mic e ver texto em tempo real. |

**Riscos:** latência do streaming no large-v3-turbo (mitigação: testar também `base`/`small` para comparar e deixar a troca pronta no ModelManager); conversão de sample rate; memória (~1,5 GB com modelo carregado — implementar descarga já pensando na Fase 5).

### Fase 3 — Notas e ditado (2–3 dias)
| Passo | Entrega |
|---|---|
| 3.1 | `MarkdownFormatter` — frontmatter §7 + nome `YYYY-MM-DD-HHmm-<tipo>.md` |
| 3.2 | `NotesStore` — seleção de pasta com security-scoped bookmark persistido |
| 3.3 | `HotkeyManager` (KeyboardShortcuts): `⌥Space` ditado, `⌥⇧N` nota |
| 3.4 | Modo 3 completo: hotkey → grava → transcreve → salva .md + som sutil |
| 3.5 | `TextInjector`: salvar clipboard → setar texto → CGEvent ⌘V → restaurar (~200ms); pedir Acessibilidade no 1º uso |
| 3.6 | `RecordingPill` (janela flutuante durante ditado) + `NotesStoreTests` |
| ✅ | Ditar em qualquer app; nota vira .md na pasta (testar com Obsidian aberto). |

**Riscos:** bookmarks security-scoped no sandbox (start/stopAccessing corretos); apps que bloqueiam paste sintético (Terminal seguro, campos de senha) — falha deve ser visível, nunca silenciosa (regra §10.5).

### Fase 4 — Reuniões (3–4 dias)
| Passo | Entrega |
|---|---|
| 4.1 | `SystemAudioService` (ScreenCaptureKit, `SCStreamConfiguration` só-áudio); permissão Screen & System Audio no 1º uso |
| 4.2 | `AudioMixer` — mic + sistema num stream único (alinhar sample rates) |
| 4.3 | Gravação longa: transcrição em blocos com timestamps `[HH:MM:SS]`, flush parcial p/ não acumular memória |
| 4.4 | Parar → salvar .md com duração no frontmatter |
| ✅ | Call de 30 min no Meet transcrita com todas as vozes. |

**Riscos:** eco (a própria voz entra pelo mic E pelo sistema quando sem fone — documentar recomendação de fone); estabilidade de gravação longa (testar 30+ min cedo).

### Fase 5 — Polimento (2–3 dias)
- SettingsView completo (pasta, modelo, hotkeys, idioma pt/en/auto)
- Launch at login (`SMAppService`), sons de feedback, animações do glass
- Instruments: CPU ocioso < 1%; descarga do modelo após ~5 min sem uso
- Passe final: warnings zero, `String(localized:)` em toda UI, testes verdes

---

## Fluxo de trabalho por tarefa

1. Uma tarefa = um diff pequeno e coeso (regra §10.2), em branch `feat/<nome>`.
2. Ciclo: ler arquivos atuais → editar → `xcodebuild build` → `xcodebuild test` → commit convencional.
3. Ao fechar uma fase: marcar checkbox no roadmap do CLAUDE.md **no mesmo commit**.
4. Nunca commitar modelos, `DerivedData/`, `xcuserdata` (adicionar ao `.gitignore` no commit inicial).

## Estimativa total

**~2 a 3 semanas** de trabalho efetivo (Fase 2 é o gargalo). Marcos de validação: fim da Fase 1 (visual aprovado), fim da Fase 2 (transcrição em tempo real funciona — se falhar aqui, replanejar antes de seguir), fim da Fase 3 (uso diário já possível: ditado + notas), Fase 4/5 completam o produto.

## Primeiros passos imediatos

1. Instalar Xcode 26 (Etapa 0) — pode rodar em paralelo com você revisando este plano.
2. Criar repo no GitHub.
3. Me avisar quando o Xcode estiver pronto → começo a gerar o código da Fase 1.
