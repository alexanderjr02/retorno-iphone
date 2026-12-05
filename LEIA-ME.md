# Retorno, app de iPhone para o retorno in-ear

App nativo de iPhone com as mesmas funções do app Android da mesa da igreja.
Ele conversa direto com o servidor que já roda no PC ligado à Yamaha, do mesmo
jeito que o app Android. Não precisa instalar nada no PC nem mexer na mesa.

## O que tem no app

- Login com o mesmo usuário e senha do app Android, e as mesmas permissões
  (quem só tem acesso à própria mix só vê a própria mix).
- Retorno: escolha da sua mix, nível, pan e liga/desliga de cada canal no seu
  fone, e o master da mix quando o usuário tem acesso a ele.
- Mix principal, camadas 1-32, ST IN, Master e "Meus" (camada com os canais
  que você escolher).
- Tela de canal: MAIN (fader, ganho, pan, +48V, fase, stereo, mono, CUE,
  grupos de mute), DYN, EQ de 4 bandas com curva, ENVIOS para todas as mixes.
- Mute Master, GEQ de 31 bandas, Saídas (atenuação, delay e fase).
- Medidores, botões CUE, modo fino, três jeitos de mostrar as faixas, e as
  mesmas opções do Setup do Android (tela acesa, toque do fader, atraso do
  fader, knob girando, seguir canal na mesa).
- Modo demonstração: em Configurar, ponha `demo` como servidor para ver o app
  funcionando sem a mesa.

## Como gerar o .ipa

O GitHub monta o app num Mac da nuvem toda vez que o projeto é enviado para
lá (receita em `.github/workflows/ipa.yml`). No fim, o arquivo
`Retorno.ipa` aparece em **Actions > Gerar IPA > Artifacts > Retorno-ipa**.
Baixe e descompacte o zip: dentro está o `Retorno.ipa`.

## Como instalar no iPhone com o Sideloadly

1. Ligue o iPhone no PC pelo cabo e abra o Sideloadly.
2. Arraste o `Retorno.ipa` para o Sideloadly.
3. Em "Apple ID", ponha o seu e clique em Start. Ele assina o app com a sua
   conta.
4. No iPhone: Ajustes > Privacidade e Segurança > Modo de Desenvolvedor >
   ligar (o iPhone reinicia).
5. No iPhone: Ajustes > Geral > VPN e Gerenciamento de Dispositivo > toque no
   seu e-mail > Confiar.
6. Abra o Retorno. Na primeira conexão o iPhone pergunta se o app pode usar a
   rede local: toque em **Permitir**. Sem isso ele não acha o PC da mesa.

Com Apple ID gratuito o app vale por **7 dias**. Depois disso ele para de
abrir e é só repetir o Sideloadly (o seu ajuste salvo continua). No Sideloadly
dá para ligar a renovação automática pelo Wi-Fi.

## Como configurar na igreja

Em Configurar:

- IP do PC da mesa: o mesmo que está no app Android.
- Porta: 12301 (a mesma do Android).
- Usuário e senha: os mesmos do Android.

Depois de escolher a sua mix uma vez, o app volta direto nela nas próximas
vezes.

## Testar em casa sem a mesa

- Sem rede: servidor `demo`.
- Com rede de verdade (iPhone falando com um PC pelo Wi-Fi): no PC, dentro
  desta pasta, rode `dart run tool/servidor_teste.dart`. Ele mostra o IP do PC.
  No iPhone use esse IP, porta 12301, usuário `bateria` e senha `1234`.

## O que está confirmado e o que não está

Confirmado no código do app Android 3.1.1 e nos testes automáticos:

- O formato das mensagens, o login (senha em MD5) e a versão que o servidor
  exige.
- O que cada controle envia em cada modo. No seu retorno, o fader manda o
  nível do envio para a sua mix, o knob manda o pan e o ON liga ou desliga o
  envio.
- As faixas de cada parâmetro, a curva do fader e as tabelas de dB, Hz e Q.
- As permissões por usuário e a escolha forçada de mix para quem não tem
  acesso à mix principal.

Ainda não testado:

- Com o servidor de verdade e a 01V96. Os testes usam uma mesa simulada que
  imita o que o app Android espera. Teste na rede da igreja, fora do horário
  de culto.
- Detalhes que só o servidor real mostra: como ele manda os nomes das saídas,
  o GEQ e os racks. Se algo vier diferente, o resto do app continua
  funcionando.
- A licença do programa do PC não foi lida, porque o instalador não foi
  aberto aqui. A edição "Standard" do servidor aceita só um celular por vez;
  se a da igreja for essa, o iPhone e um Android não conectam ao mesmo tempo.

## Pastas

- `lib/proto`: formato das mensagens.
- `lib/net`: conexão TCP e senha.
- `lib/engine`: estado da mesa e regras de cada modo.
- `lib/ui`: telas.
- `lib/sim`: mesa simulada (modo demo e testes).
- `test`: testes automáticos (`flutter test`).
- `docs/analise`: esquema recuperado do APK, tabelas e ferramentas de análise.
