## Teste da mini IA do bot-baiak-nim: empacotamento ternario,
## limite do ajuste e aprendizado mudando a saida.
import std/[os, strutils]
import std/unittest
import mini_ia

suite "mini IA bot-baiak-nim":
  test "empacotamento ternario 5 por byte sem erro":
    var pesos: seq[int]
    for i in 0 ..< 20: pesos.add((i mod 3) - 1)
    let bytes = empacotarTernario(pesos)
    check bytes.len == 4
    check desempacotarTernario(bytes, 20) == pesos

  test "sem dados devolve a base e extremo respeita o limite":
    let ia = novaMiniIaBaiak()
    check ia.intervaloVerificacaoDescansoMs(MedidasBaiak()) == AjusteBase
    var m = MedidasBaiak()
    m.errosRecentes = 1000.0
    let ajuste = ia.intervaloVerificacaoDescansoMs(m)
    check ajuste >= AjusteMinimo and ajuste <= AjusteMaximo

  test "aprendizado muda a saida":
    var ia = novaMiniIaBaiak()
    var m = MedidasBaiak()
    m.errosRecentes = 5.0
    let antes = ia.intervaloVerificacaoDescansoMs(m)
    for _ in 1 .. 30:
      ia.registrarResultado(m, funcionou = false)
    let depois = ia.intervaloVerificacaoDescansoMs(m)
    echo "  ajuste antes=", antes, " depois de aprender=", depois,
         " pesos=", ia.pesos, " empacotados=", ia.pesosEmpacotados().len, " byte(s)"
    check depois != antes

suite "log persistente mini IA bot-baiak-nim":
  test "aprender grava log legivel e nova instancia retoma":
    let caminho = getTempDir() / "mini_ia_log_teste_bot-baiak-nim.log"
    removeFile(caminho)
    var m = MedidasBaiak()
    m.latenciaEnvioMs = 1000.0
    var ia = novaMiniIaBaiak(caminho)
    for _ in 1 .. 30:
      ia.registrarResultado(m, funcionou = false)
    check fileExists(caminho)
    let conteudo = readFile(caminho)
    check "ts=" in conteudo
    check "entradas=" in conteudo
    check "ajuste=" in conteudo
    check "resultado=ruim" in conteudo
    check "pesos=" in conteudo
    var ia2 = novaMiniIaBaiak(caminho)
    check ia2.pesos == ia.pesos
    check ia2.intervaloVerificacaoDescansoMs(m) == ia.intervaloVerificacaoDescansoMs(m)
    echo "  log: ", conteudo.splitLines()[^2]
    removeFile(caminho)

  test "log ausente ou corrompido nao quebra":
    let caminho = getTempDir() / "mini_ia_log_teste_bot-baiak-nim.log"
    removeFile(caminho)
    check novaMiniIaBaiak(caminho).pesos == novaMiniIaBaiak("").pesos
    writeFile(caminho, "lixo sem pesos\npesos=zz\npesos=\n")
    check novaMiniIaBaiak(caminho).pesos == novaMiniIaBaiak("").pesos
    removeFile(caminho)

suite "aprendizado ligado no loop bot-baiak-nim":
  test "ciclo do loop grava bom/ruim no log e retoma pesos":
    # Mesmo caminho do runLoop no descanso: ajusteDoCiclo com
    # medidas reais, fecharCiclo com o sinal real da sala.
    let caminho = getTempDir() / "mini_ia_loop_teste_bot-baiak-nim.log"
    removeFile(caminho)
    var ciclo = novoCicloAprendizadoBaiak(caminho)
    let medidas = MedidasBaiak(errosRecentes: 1.0,
      latenciaEnvioMs: 250.0, sincronizacoesOk: 3.0, contasAtivas: 2.0)
    let ajuste = ciclo.ajusteDoCiclo(medidas)
    check ajuste >= AjusteMinimo and ajuste <= AjusteMaximo
    ciclo.fecharCiclo(true)   # sala conectada e envio aceito
    ciclo.fecharCiclo(true)   # sem ciclo aguardando: nao grava de novo
    discard ciclo.ajusteDoCiclo(medidas)
    ciclo.fecharCiclo(false)  # sala caiu ou envio falhou
    let linhas = readFile(caminho).splitLines()
    var gravadas = 0
    for l in linhas:
      if l.len > 0: inc gravadas
    check gravadas == 2
    check "resultado=bom" in linhas[0]
    check "resultado=ruim" in linhas[1]
    check "entradas=0.200,0.125,0.600,0.500" in linhas[0]
    var retomada = novaMiniIaBaiak(caminho)
    check retomada.pesos == ciclo.ia.pesos
    echo "  loop: ajuste=", ajuste, " linhas=", gravadas,
         " pesos=", ciclo.ia.pesos
    removeFile(caminho)

  test "falha de escrita do log nao derruba o ciclo":
    var ciclo = novoCicloAprendizadoBaiak(
      getTempDir() / "mini_ia_sem_dir_xyz" / "mini_ia.log")
    discard ciclo.ajusteDoCiclo(MedidasBaiak(sincronizacoesOk: 1.0))
    ciclo.fecharCiclo(true)  # nao pode levantar excecao
    check not ciclo.aguardando
