# Whisper Agcreation AI — Instrução do Projeto

> **Este arquivo é a fonte de verdade do projeto.** Todo agente de AI (Claude Code ou outro) deve ler este documento antes de qualquer alteração e obedecê-lo integralmente. Em caso de conflito entre um pedido pontual e estas regras, sinalizar o conflito antes de agir.

App nativo de macOS para transcrição local de áudio (reuniões, ditado e notas rápidas) com saída em Markdown. 100% offline, leve, roda em segundo plano na barra de menus. Visual Liquid Glass, estilo Control Center do macOS 26.

---

## 1. Identidade do projeto

| Item | Valor |
|---|---|
| Nome | **Whisper Agcreation AI** |
| Bundle ID | `com.agcreation.whisperai` |
| Target | macOS 26+ (Tahoe), Apple Silicon (M1+) |
| Repo | `github.com/alexbullgomes/whisper-agcreation-ai` |
| Logger subsystem | `com.agcreation.whisperai` |

## 2. Princípios (inegociáveis)

1. **Local-first.** Nenhum dado de áudio/texto sai da máquina. Sem analytics, sem chamadas de rede — exceto o download único dos modelos Whisper.
2. **Leve e invisível.** App de menu bar (`MenuBarExtra`), sem Dock, sem janela principal. CPU ocioso < 1%.
3. **Simples > completo.** Nenhuma feature fora do roadmap sem atualizar este documento primeiro.
4. **Markdown é o banco de dados.** Toda saída é `.md` em pasta escolhida pelo usuário (compatível com Obsidian). Proibido introduzir SQLite/CoreData/SwiftData.

## 3. Stack (fechada)

- **Swift 6 + SwiftUI**, strict concurrency ativado
- **WhisperKit** (`argmaxinc/WhisperKit`) — motor de transcrição; modelo padrão `whisper-large-v3-turbo`
- **KeyboardShortcuts** (`sindresorhus/KeyboardShortcuts`) — hotkeys globais
- **Nenhuma outra dependência.** Agentes NÃO adicionam packages sem aprovação explícita do Alex registrada neste arquivo.

## 4. Comandos

```bash
# Build
xcodebuild -scheme WhisperAgcreationAI -destination 'platform=macOS' build

# Testes
xcodebuild -scheme WhisperAgcreationAI -destination 'platform=macOS' test

# Rodar: abrir via Xcode (app de menu bar precisa de sessão de UI)
```

Todo trabalho de agente termina com **build passando e testes verdes**. Se não compilar, a tarefa não está pronta.

## 5. Mapa de módulos e responsabilidades

```
WhisperAgcreationAI/
├── App/
│   ├── WhisperAgcreationAIApp.swift   # @main, MenuBarExtra, injeção de dependências
│   └── AppState.swift                 # estado global @Observable: .idle | .recordingMeeting | .dictating | .processing
├── Core/                              # lógica pura — NUNCA importa SwiftUI
│   ├── Audio/
│   │   ├── MicCaptureService.swift    # AVAudioEngine (microfone)
│   │   ├── SystemAudioService.swift   # ScreenCaptureKit (áudio do sistema p/ reuniões)
│   │   └── AudioMixer.swift           # combina mic + sistema num stream único
│   ├── Transcription/
│   │   ├── TranscriptionEngine.swift  # ÚNICO ponto de contato com WhisperKit
│   │   └── ModelManager.swift         # download, cache, troca e descarga do modelo
│   ├── Hotkeys/
│   │   ├── HotkeyManager.swift        # registro dos atalhos globais
│   │   └── TextInjector.swift         # insere transcrição no app ativo (CGEvent ⌘V, preserva clipboard)
│   └── Notes/
│       ├── NotesStore.swift           # cria/salva .md (security-scoped bookmark da pasta)
│       └── MarkdownFormatter.swift    # frontmatter + timestamps
├── UI/                                # SwiftUI — NUNCA fala com WhisperKit/AVAudioEngine direto
│   ├── MenuBar/
│   │   ├── ControlPanelView.swift     # popover principal (estilo Control Center)
│   │   └── MenuBarIcon.swift          # SF Symbol waveform + estados
│   ├── Components/
│   │   ├── GlassCard.swift            # container .glassEffect() reutilizável
│   │   ├── GlassButton.swift          # botões circulares/pills
│   │   ├── AudioLevelBar.swift        # medidor de nível em tempo real
│   │   └── RecordingPill.swift        # indicador flutuante durante ditado
│   └── Settings/
│       └── SettingsView.swift         # pasta de notas, modelo, hotkeys, idioma (pt/en/auto)
└── Tests/
    ├── TranscriptionEngineTests.swift
    └── NotesStoreTests.swift
```

**Fronteiras (agentes devem respeitar):**
- `UI/` → só conversa com `AppState` e services via protocolos.
- `Core/` → sem `import SwiftUI`. Services de áudio são `actor`; atualizações de UI via `@MainActor`.
- Um arquivo = uma responsabilidade. Máx. ~250 linhas; passou, divide.

## 6. Os 3 modos de uso

### Modo 1 — Reunião
Botão no popover (ou hotkey) → `AudioMixer` captura **mic + áudio do sistema** (todos os participantes de Zoom/Meet/Teams) → transcrição em streaming no popover e no pill flutuante → ao parar, salva `.md` com timestamps por bloco de fala. Resumo por IA fica **fora do app** (o `.md` é levado ao Claude manualmente).

### Modo 2 — Ditado global
Hotkey (padrão `⌘ + M`, configurável; `Esc` cancela durante a gravação) → pill Liquid Glass indica escuta → parar → transcreve → `TextInjector` cola no campo ativo: salva clipboard, injeta texto, simula ⌘V, restaura clipboard (~200ms). Requer permissão de Acessibilidade.

### Modo 3 — Nota rápida (segundo cérebro)
Hotkey (padrão `⌥⇧ + N`) → grava (pill flutuante mostra a transcrição ao vivo), transcreve e salva `.md` direto na pasta. Feedback: som sutil + ícone da menu bar.

## 7. Formato dos arquivos Markdown

Nome: `YYYY-MM-DD-HHmm-<tipo>.md` (ex.: `2026-07-11-1432-reuniao.md`)

```markdown
---
data: 2026-07-11 14:32
tipo: reuniao | nota | ditado | arquivo
duracao: 32m14s
modelo: large-v3-turbo
tags: []
---

# Reunião — 11 jul 2026

## Transcrição

**[00:00:12]** Fala transcrita...
```

Notas rápidas dispensam timestamps (só frontmatter + texto).

## 8. UI — Liquid Glass (referência: Control Center macOS 26)

- Popover ~360pt, cards com `.glassEffect()` e `GlassEffectContainer` para elementos que se fundem.
- Ordem: card "Gravar Reunião" com timer → linha com 2 botões circulares (Ditado | Nota, hotkeys em legenda) → medidor de áudio (estilo slider de Sound) → card de status (modelo, idioma) → pill "Configurações" no rodapé.
- SF Pro, SF Symbols, HIG. Sem cores/fontes customizadas — o glass é a identidade. Sem dark mode manual (o material se adapta).
- Ícone menu bar: `waveform` — vermelho sutil gravando, pulso processando.

## 9. Permissões — pedir no momento do uso, nunca no onboarding

| Permissão | Uso | Quando |
|---|---|---|
| `NSMicrophoneUsageDescription` | Todos os modos | 1ª gravação |
| Screen & System Audio (ScreenCaptureKit) | Reuniões | 1ª gravação de reunião |
| Acessibilidade | `TextInjector` | 1º ditado |
| App Sandbox (ativado) | `user-selected.read-write` p/ pasta de notas | Setup |

## 10. Regras para agentes de AI

1. **Leia antes de editar.** Sempre inspecione o arquivo atual antes de modificar; nunca gere código "de memória" sobre arquivo existente.
2. **Diffs pequenos.** Uma tarefa = uma mudança coesa. Não refatore código não relacionado no mesmo commit.
3. **Sem dependências novas** (regra §3). Sem novos targets, sem scripts de build extras.
4. **Sem TODOs órfãos.** Ou implementa, ou registra no roadmap (§12).
5. **Erros nunca silenciosos.** Proibido `try?` em caminho crítico; todo `catch` loga via `os.Logger` (subsystem §1) ou mostra feedback ao usuário.
6. **Código em inglês, UI em PT-BR** com `String(localized:)` desde o dia 1. Comentários mínimos.
7. **Ao concluir uma fase**, marcar o checkbox no roadmap (§12) no mesmo commit.
8. **Nunca commitar** modelos Whisper, `DerivedData/`, `xcuserdata`.
9. **Segurança do escopo:** agentes não alteram entitlements, Info.plist de permissões ou lógica do `TextInjector` sem descrever o impacto e pedir confirmação.
10. **Critério de pronto universal:** compila + testes verdes + roda sem warnings novos.

## 11. Git

- Branch principal `main`; features em `feat/<nome>`, correções em `fix/<nome>`.
- Conventional Commits em inglês: `feat:`, `fix:`, `refactor:`, `docs:`, `test:`.
- Primeiro commit só quando a Fase 1 compilar e rodar.

## 12. Roadmap

### Fase 1 — Esqueleto
- [x] Projeto Xcode + `MenuBarExtra` + injeção de dependências
- [x] Popover Liquid Glass estático (layout §8, dados mock)
- [x] Ícone menu bar com 3 estados
- **Pronto quando:** app abre, popover fiel à referência, zero funcionalidade. Commit inicial.

### Fase 2 — Transcrição core
- [x] WhisperKit integrado + `ModelManager` (download do large-v3-turbo com progresso)
- [x] `MicCaptureService` + streaming aparecendo no popover
- **Pronto quando:** falar no mic e ver texto em tempo real.

### Fase 3 — Notas e ditado
- [x] `NotesStore` + `MarkdownFormatter` (Modo 3 completo)
- [x] `HotkeyManager` + `TextInjector` + `RecordingPill` (Modo 2 completo, permissão de Acessibilidade) — antecipado na Fase 2
- **Pronto quando:** hotkey → falar → texto colado em qualquer app; nota → `.md` na pasta.

### Fase 4 — Reuniões e arquivos
- [x] `SystemAudioService` (ScreenCaptureKit) + `AudioMixer`
- [x] Gravação longa com streaming + timestamps + salvamento
- [x] Transcrever arquivo local de áudio/vídeo (qualquer formato AVFoundation: mp3, m4a, wav, mp4, mov…) → `.md` com timestamps
- **Pronto quando:** call de 30 min do Meet transcrita com todas as vozes; arquivo importado vira `.md`.

### Fase 5 — Polimento
- [x] Settings completo (pasta, modelo, hotkeys, idioma)
- [x] Launch at login (`SMAppService`), sons de feedback, animações do glass
- [x] Modelo descarregado após ~5 min sem uso
- [ ] Instruments: CPU ocioso < 1% (medição manual no Instruments pendente)

## 13. Fora do escopo (v1)

- Resumo automático por IA dentro do app
- Diarização de falantes
- Nuvem, contas, telemetria
- Intel ou macOS < 26
- Editor de notas embutido (Obsidian/Finder resolvem)

---
*Última atualização: 2026-07-11 — mantido por Alex (AG Creation). Agentes: proponham edições a este arquivo via commit `docs:` separado.*
