# SmartFloor

Aplicativo Flutter para levantamento e análise preliminar de plantas baixas 2D.

## Requisitos

- Git.
- Flutter `>=3.47.0` e Dart `^3.13.0` (use a mesma versão mínima do CI para reproduzir as validações).
- Para Android: Android SDK, dispositivo/emulador configurado e Java 17.
- Um projeto Supabase com Auth, banco PostgreSQL e Storage habilitados.

Confira a instalação do Flutter e as licenças do Android SDK:

```sh
flutter doctor
flutter doctor --android-licenses
```

O alvo de execução documentado e validado pelo CI é Android. Para compilar iOS é necessário macOS com Xcode; Windows e Linux exigem suas toolchains nativas correspondentes.

## Configurar e executar

1. Clone o repositório e entre na pasta do projeto:

```sh
git clone https://github.com/joaozmaciel/smartfloor.git
cd smartfloor
```
2. Na raiz do projeto, instale as dependências e crie sua configuração local:

PowerShell:

```powershell
flutter pub get
Copy-Item env.example.json env.json
```

macOS/Linux:

```sh
flutter pub get
cp env.example.json env.json
```

3. No painel do Supabase, crie/abra o projeto e copie a **Project URL** e a **publishable key** para `SUPABASE_URL` e `SUPABASE_PUBLISHABLE_KEY` em `env.json`. Não coloque valores reais em `env.example.json`.
4. Configure o banco e o Storage conforme a seção abaixo.
5. Execute no Android:

```sh
flutter run --dart-define-from-file=env.json
```

No VS Code, a configuração **SmartFloor** também carrega `env.json` ao iniciar com F5. Para gerar um APK para instalar no dispositivo, inclua a mesma configuração:

```sh
flutter build apk --release --dart-define-from-file=env.json
```

Para selecionar um dispositivo específico, use `flutter devices` e passe seu ID com `flutter run -d <device-id> --dart-define-from-file=env.json`.

### Distribuicao dos comodos

Depois de capturar ou importar uma imagem/planta, o usuario informa as medidas
do ambiente e escolhe de 1 a 12 comodos. O editor inicia com uma grade regular
distribuida nessas dimensoes; ela e um rascunho editavel, nao um reconhecimento
automatico das divisoes da imagem.

### Medicao guiada por AR (Android)
`env.json` é local e ignorado pelo Git. Cada clone precisa criá-lo. O cliente usa somente a publishable key; nunca use chaves `secret` ou `service_role` no aplicativo. A configuração de Auth (por exemplo, confirmação de e-mail e URLs de redirecionamento, se habilitadas) deve corresponder ao ambiente do projeto Supabase.

## Banco de dados e Storage

Em um projeto Supabase novo, aplique as migrações com `supabase db push` conforme a seção de IA abaixo, ou execute integralmente estes arquivos no **SQL Editor** do painel, na ordem apresentada. Cada arquivo deve ser executado uma única vez nesse banco:

1. `supabase/migrations/20261125160500_create_projects.sql`
2. `supabase/migrations/20261126090000_projects_persistence.sql`
3. `supabase/migrations/20261127103000_add_project_dimensions.sql`
4. `supabase/migrations/20261128120000_ai_usage_quota.sql`

A segunda migração configura a persistência completa, RLS e o bucket privado `project-backgrounds`. O bucket permite imagens JPEG, PNG, WebP e PDF; o limite de tamanho efetivo continua sujeito aos limites do plano/configuração do Supabase. Os arquivos usam o caminho `<user_id>/<project_id>/background`. A aplicação não envia `user_id`; o banco associa cada projeto ao usuário autenticado. As políticas RLS limitam leitura, gravação e exclusão aos projetos do próprio usuário e aos arquivos dentro da pasta do usuário.

Se o projeto Supabase já tiver dados, faça backup e revise o estado do schema antes de aplicar mudanças. Não execute essas instruções de banco de desenvolvimento sobre produção sem uma revisão e um plano de migração.

## Recursos de IA

As estimativas de medidas, a extração de geometria da planta e o assistente usam Supabase Edge Functions e a API Gemini. Para habilitar os três recursos no projeto Supabase:

1. Instale e autentique o [Supabase CLI](https://supabase.com/docs/guides/cli) e vincule este checkout ao projeto:

```sh
supabase login
supabase link --project-ref <project-ref>
```

2. Aplique todas as migrações pendentes. Isso inclui `20261128120000_ai_usage_quota.sql`, usado pelas duas funções de imagem para limitar o uso por conta:

```sh
supabase db push --remote
```

3. Cadastre uma chave da API Gemini como segredo do servidor. Obtenha a chave no [Google AI Studio](https://aistudio.google.com/apikey); ela não deve ser colocada em `env.json` nem no app Flutter:

```sh
supabase secrets set GEMINI_API_KEY=<sua-chave>
```

Opcionalmente, defina o modelo Gemini usado pelas funções:

```sh
supabase secrets set GEMINI_MODEL=gemini-2.5-flash
```

4. Publique as três funções:

```sh
supabase functions deploy smartfloor-assistant
supabase functions deploy estimate-room-dimensions
supabase functions deploy extract-floor-plan
```

As funções exigem usuário autenticado (`verify_jwt = true`). As duas funções de imagem também usam as variáveis padrão `SUPABASE_URL`, `SUPABASE_ANON_KEY` e `SUPABASE_SERVICE_ROLE_KEY` do ambiente Edge Functions para validar a conta e consumir a cota. Nunca coloque a chave `service_role` no aplicativo.

Se uma chamada falhar, consulte **Supabase Dashboard → Edge Functions → Logs**. Erro `503` costuma indicar segredo ausente ou migração de cotas não aplicada; `401` indica sessão ausente ou inválida; `429` indica cota diária atingida.

`projects.data` guarda um documento JSON versionado (`version: 1`) com `floorPlan` (terreno e cômodos definidos pela lista ordenada de vértices em metros), `background` (origem, escala, arquivo e caminho no Storage) e `analysis` (dados do terreno e parâmetros municipais). Áreas e perímetros são recalculados a partir dos vértices; as colunas de área e quantidade de cômodos são resumos para a listagem. Alertas e PDFs são gerados novamente e não são persistidos.

```json
{
  "version": 1,
  "floorPlan": {
    "name": "Casa",
    "lot": { "name": "Terreno", "vertices": [{ "x": 0, "y": 0 }, { "x": 10, "y": 0 }, { "x": 10, "y": 20 }, { "x": 0, "y": 20 }] },
    "rooms": [{ "name": "Sala", "vertices": [{ "x": 1, "y": 1 }, { "x": 5, "y": 1 }, { "x": 5, "y": 4 }, { "x": 1, "y": 4 }] }]
  },
  "background": {
    "captureMode": "imageOrPdf",
    "wasPdf": false,
    "fileName": "planta.png",
    "storagePath": "<user_id>/<project_id>/background",
    "originX": 0,
    "originY": 0,
    "metersPerPixel": 0.0123
  },
  "analysis": {
    "site": { "widthM": 10, "lengthM": 20, "frontSetbackM": 5, "leftSetbackM": 1 },
    "settings": { "minFrontSetbackM": 0, "minSideSetbackM": 0, "minRearSetbackM": 0, "maxOccupancyPercent": 0 }
  }
}
```

`lot`, `background`, `analysis` e `background.storagePath` podem ser `null`. Cada polígono real deve ter pelo menos três vértices.

O cadastro grava nome, telefone, WhatsApp, CEP, cidade, idade e a versão/data de aceite dos termos como metadados do usuário do Supabase Auth. A senha é enviada somente ao fluxo de autenticação e nunca é salva em uma tabela da aplicação.

## Validar

```sh
dart analyze
flutter test
flutter build apk --debug
```

Esses três comandos também são executados automaticamente pelo GitHub Actions em push e pull request para `main` e `master`. O CI não precisa das credenciais do Supabase: os testes usam configurações/repositórios isolados e o app recebe a configuração somente ao ser executado localmente.
