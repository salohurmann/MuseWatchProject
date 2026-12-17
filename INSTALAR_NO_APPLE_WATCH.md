# Instalar o MuseWatch no Apple Watch Series 10 (sem Mac)

Tudo já está pronto neste repositório para gerar o arquivo **`MuseWatch.ipa`** (que contém o app companion iOS + o **`MuseWatch.app`** do Apple Watch Series 10 embutido) usando um Mac real na nuvem do GitHub gratuitamente.

---

## Passo 1 — Gerar o `MuseWatch.ipa` (2 minutos, grátis)

1. Crie um repositório vazio no **GitHub** (ex.: `MuseWatchProject`).
2. No PowerShell, rode:
   ```powershell
   cd C:\Users\Usuario\.gemini\antigravity\scratch\MuseWatchProject
   git remote add origin https://github.com/SEU_USUARIO/MuseWatchProject.git
   git push -u origin main
   ```
3. Abra a aba **Actions** no seu repositório do GitHub.
4. Aguarde o workflow **"Build MuseWatch.ipa (iOS + watchOS Series 10)"** ficar verde (~3 min).
5. No final da página do workflow, clique em **Artifacts → `MuseWatch-IPA`** e baixe o arquivo **`MuseWatch.ipa`**.

---

## Passo 2 — Instalar no iPhone + Apple Watch Series 10 pelo Windows

1. Ative o **Modo de Desenvolvedor** no iPhone e no Apple Watch (*Ajustes → Privacidade e Segurança → Modo de Desenvolvedor*).
2. No Windows, abra o **[Sideloadly](https://sideloadly.io/)** (ou use um serviço de assinatura / TestFlight).
3. Conecte o **iPhone** no PC via cabo USB.
4. Arraste o **`MuseWatch.ipa`** para o Sideloadly, coloque seu Apple ID e clique em **Start**.
   > **Nota sobre assinatura Apple:** com conta Apple gratuita, a Apple pode limitar o número de App IDs ou recusar extensões/apps de Apple Watch (expira em 7 dias). Com uma conta **Apple Developer** (ou serviço de certificado de assinatura de desenvolvedor), o iPhone instala automaticamente o **MuseWatch** no Apple Watch Series 10 pareado (verifique no app **Watch** do iPhone → *Instalados no Apple Watch*).

---

## Passo 3 — Conectar ao `muse-proxy`

1. No Windows, deixe o servidor rodando:
   ```powershell
   cd C:\Users\Usuario\.gemini\antigravity\scratch\MuseWatchProject\muse-proxy
   npm start
   ```
2. Abra o app **MuseWatch** no iPhone, confira o endereço (`ws://192.168.15.3:8080` no Wi-Fi ou sua URL `wss://` do Tailscale Funnel para usar no 4G) e toque em **Sincronizar com o Apple Watch**.
3. Abra o **MuseWatch** no seu **Apple Watch Series 10** e converse com o avatar em 60 fps!
