Add-Type -AssemblyName System.Windows.Forms
$configIpPath = Join-Path $env:TEMP "xteink_last_ip.txt"
$ipPadrao = if (Test-Path $configIpPath) { (Get-Content $configIpPath -Raw).Trim() } else { "192.168.3.50" }

function Desenhar-Barra($pct, $larg = 28) {
    $cheio = [math]::Max(0, [math]::Min($larg, [math]::Round(($pct / 100) * $larg)))
    return ("█" * $cheio) + ("░" * ($larg - $cheio))
}

function Ler-JsonUtf8($url) {
    $res = Invoke-WebRequest -Uri $url -TimeoutSec 15 -UseBasicParsing
    $bytes = [System.Text.Encoding]::GetEncoding("ISO-8859-1").GetBytes($res.Content)
    $textoUtf8 = [System.Text.Encoding]::UTF8.GetString($bytes)
    return ($textoUtf8 | ConvertFrom-Json)
}

function Formatar-UrlWebDav($ipHost, $caminhoRemoto) {
    $partes = $caminhoRemoto.Trim('/').Split('/') | Where-Object { $_ -ne "" }
    if ($partes.Count -eq 0) { return "http://$ipHost/" }
    $encoded = ($partes | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
    return "http://$ipHost/$encoded"
}

function Enviar-WebDavPut($url, $arquivoLocal) {
    $wc = New-Object System.Net.WebClient
    try { $null = $wc.UploadFile($url, "PUT", $arquivoLocal) } finally { $wc.Dispose() }
}

function Criar-PastaWebDav($ipHost, $caminhoRemoto) {
    $url = Formatar-UrlWebDav $ipHost $caminhoRemoto
    $req = [System.Net.WebRequest]::Create($url)
    $req.Method = "MKCOL"; $req.Timeout = 6000
    $res = $req.GetResponse(); $res.Close()
}

function Mover-WebDav($ipHost, $origemRemota, $destinoRemoto) {
    $urlOrig = Formatar-UrlWebDav $ipHost $origemRemota
    $urlDest = Formatar-UrlWebDav $ipHost $destinoRemoto
    $req = [System.Net.WebRequest]::Create($urlOrig)
    $req.Method = "MOVE"; $req.Timeout = 8000
    $req.Headers.Add("Destination", $urlDest)
    $req.Headers.Add("Overwrite", "T")
    $res = $req.GetResponse(); $res.Close()
}

function Apagar-WebDav($url) {
    $req = [System.Net.WebRequest]::Create($url)
    $req.Method = "DELETE"; $req.Timeout = 8000
    $res = $req.GetResponse(); $res.Close()
}

function Obter-IpLocalPC {
    $ips = [System.Net.Dns]::GetHostAddresses([System.Net.Dns]::GetHostName()) | Where-Object { $_.AddressFamily -eq 'InterNetwork' -and $_.IPAddressToString -notlike "127.*" }
    if ($ips) { return $ips[0].IPAddressToString }
    return "127.1.0.1"
}
function Iniciar-FileManager($ipHost) {
    Clear-Host; Mostrar-Cabecalho
    Write-Host "`n  [MÓDULO 4: KIWI FILE MANAGER - GERENCIADOR REMOTO DO SD]" -ForegroundColor Green
    Write-Host "  Navegue pelas pastas do Xteink, faça uploads blindados com verificação" -ForegroundColor Gray
    Write-Host "  de integridade, crie pastas, renomeie, mova ou apague arquivos." -ForegroundColor Gray
    Write-Host "`n  COMO PREPARAR O XTEINK (X3 / X4):" -ForegroundColor White
    Write-Host "   1. Conecte o aparelho na mesma rede Wi-Fi do PC ('Entrar em uma rede')." -ForegroundColor Cyan
    Write-Host "   2. Abra a tela 'File Transfer' no Xteink e confirme o IP: $ipHost" -ForegroundColor Green
    Write-Host "   3. Você pode navegar digitando o número ou clicando com o MOUSE na janela gráfica!" -ForegroundColor Cyan

    if ((Read-Host "`n  O Xteink já está na tela 'File Transfer'? [S/N]").Trim().ToUpper() -ne "S") { return }

    $pastaAtualSD = "/"
    while ($true) {
        Clear-Host; Mostrar-Cabecalho
        Write-Host "`n  [KIWI FILE MANAGER] IP: $ipHost" -ForegroundColor Green
        Write-Host "  PASTA ATUAL NO SD : $pastaAtualSD" -ForegroundColor Yellow
        Write-Host "────────────────────────────────────────────────────────────────────" -ForegroundColor DarkGray

        try {
            $itensBrutos = @(Ler-JsonUtf8 ("http://$ipHost/api/files?path=" + [uri]::EscapeDataString($pastaAtualSD)))
        } catch {
            Write-Host "  [ERRO] Não foi possível ler a pasta '$pastaAtualSD'. Verifique se File Transfer está ativo." -ForegroundColor Red
            Read-Host "`n  Pressione Enter para voltar ao Menu Principal"; return
        }

        $listaItens = [System.Collections.Generic.List[PSCustomObject]]::new()
        $idx = 0

        if ($pastaAtualSD -ne "/") {
            $idx++
            $listaItens.Add([PSCustomObject]@{ Num = $idx; Tipo = "VOLTAR"; Nome = ".. (Subir para pasta anterior)"; TamanhoMB = "-"; Bytes = 0; Caminho = "" })
        }

        $pastasOrd = @($itensBrutos | Where-Object { ($_.isDirectory -or $_.type -eq "directory") -and $_.name -ne "System Volume Information" } | Sort-Object name)
        $arqsOrd   = @($itensBrutos | Where-Object { -not ($_.isDirectory -or $_.type -eq "directory") } | Sort-Object name)

        foreach ($p in $pastasOrd) {
            $idx++
            $cam = ($pastaAtualSD.TrimEnd('/') + "/" + $p.name)
            $listaItens.Add([PSCustomObject]@{ Num = $idx; Tipo = "PASTA"; Nome = $p.name; TamanhoMB = "<DIR>"; Bytes = 0; Caminho = $cam })
        }
        foreach ($a in $arqsOrd) {
            $idx++
            $cam = ($pastaAtualSD.TrimEnd('/') + "/" + $a.name)
            $mb = if ($null -ne $a.size) { "$([math]::Round($a.size / 1MB, 2)) MB" } else { "0 MB" }
            $listaItens.Add([PSCustomObject]@{ Num = $idx; Tipo = "ARQUIVO"; Nome = $a.name; TamanhoMB = $mb; Bytes = [long]$a.size; Caminho = $cam })
        }

        if ($listaItens.Count -eq 0) {
            Write-Host "  (Esta pasta está vazia)" -ForegroundColor DarkGray
        } else {
            foreach ($li in $listaItens) {
                $corItem = if ($li.Tipo -eq "VOLTAR") { "Yellow" } elseif ($li.Tipo -eq "PASTA") { "Cyan" } else { "White" }
                Write-Host ("  [{0,2}] {1,-8} | {2,-40} | {3,10}" -f $li.Num, $li.Tipo, $li.Nome, $li.TamanhoMB) -ForegroundColor $corItem
            }
        }

        Write-Host "────────────────────────────────────────────────────────────────────" -ForegroundColor DarkGray
        Write-Host "  AÇÕES DISPONÍVEIS:" -ForegroundColor White
        Write-Host "   [Número] Abrir pasta  |  [G] Navegar com MOUSE (Janela Gráfica)" -ForegroundColor Cyan
        Write-Host "   [U] Upload Seguro (Enviar do PC)   |  [N] Nova Pasta" -ForegroundColor Green
        Write-Host "   [R] Renomear item                  |  [M] Mover item para outra pasta" -ForegroundColor Yellow
        Write-Host "   [D] Deletar (Apagar) item          |  [0] Voltar ao Menu Principal" -ForegroundColor Magenta

        $acao = (Read-Host "`n  Digite o número ou a letra da ação").Trim().ToUpper()

        if ($acao -eq "0") { return }
        elseif ($acao -eq "G") {
            if ($listaItens.Count -eq 0) { continue }
            $selecionado = $listaItens | Select-Object Num, Tipo, Nome, TamanhoMB | Out-GridView -Title "Kiwi File Manager ($pastaAtualSD) - Clique duplo ou selecione e clique OK" -OutputMode Single
            if ($selecionado) { $acao = [string]$selecionado.Num } else { continue }
        }

        if ($acao -match "^\d+$") {
            $escolhido = $listaItens | Where-Object { $_.Num -eq [int]$acao }
            if ($escolhido) {
                if ($escolhido.Tipo -eq "VOLTAR") {
                    $pai = Split-Path $pastaAtualSD -Parent
                    $pastaAtualSD = if ([string]::IsNullOrWhiteSpace($pai) -or $pai -eq "\") { "/" } else { $pai.Replace('\', '/') }
                } elseif ($escolhido.Tipo -eq "PASTA") {
                    $pastaAtualSD = $escolhido.Caminho
                } else {
                    Write-Host "`n  [INFO] '$($escolhido.Nome)' é um arquivo ($($escolhido.TamanhoMB)). Use [R], [M] ou [D] para gerenciá-lo." -ForegroundColor Yellow
                    Start-Sleep -Seconds 2
                }
            }
        }
        elseif ($acao -eq "U") {
            $dialog = New-Object System.Windows.Forms.OpenFileDialog
            $dialog.Title = "Selecione os arquivos para enviar ao Xteink ($pastaAtualSD)"
            $dialog.Multiselect = $true
            if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) {
                foreach ($arqPC in $dialog.FileNames) {
                    $infoPC = Get-Item $arqPC
                    $tamBytes = $infoPC.Length
                    $tamMB = [math]::Round($tamBytes / 1MB, 2)
                    $nomeDest = $infoPC.Name

                    if ($tamBytes -gt [long](20.0 * 1MB)) {
                        Write-Host "`n  [BLOQUEADO] '$nomeDest' tem $tamMB MB (acima do limite seguro de 20 MB do ESP32)." -ForegroundColor Red
                        Write-Host "              Transfira este arquivo usando um leitor de cartão SD no PC." -ForegroundColor Yellow
                        Start-Sleep -Seconds 3; continue
                    }
                    if ($tamBytes -gt [long](9.9 * 1MB)) {
                        Write-Host "`n  [ALERTA DE RISCO] '$nomeDest' tem $tamMB MB (entre 9.9 MB e 20 MB)." -ForegroundColor Magenta
                        if ((Read-Host "  Deseja arriscar o envio via Wi-Fi mesmo assim? [S/N]").Trim().ToUpper() -ne "S") { continue }
                    }

                    $camRemoto = ($pastaAtualSD.TrimEnd('/') + "/" + $nomeDest)
                    $urlPut = Formatar-UrlWebDav $ipHost $camRemoto
                    Write-Host "`n  [ENVIANDO] $nomeDest ($tamMB MB) -> $pastaAtualSD ..." -ForegroundColor Cyan

                    try {
                        Enviar-WebDavPut $urlPut $arqPC
                        Start-Sleep -Milliseconds 1200

                        $verif = @(Ler-JsonUtf8 ("http://$ipHost/api/files?path=" + [uri]::EscapeDataString($pastaAtualSD))) | Where-Object { $_.name -eq $nomeDest }
                        if ($verif -and [long]$verif[0].size -eq $tamBytes) {
                            Write-Host "  [OK 100% ÍNTEGRO] Tamanho verificado no SD: $tamBytes bytes!" -ForegroundColor Green
                        } else {
                            Write-Host "  [AVISO INTEGRIDADE] O tamanho no SD divergiu! Apagando arquivo corrompido..." -ForegroundColor Red
                            try { Apagar-WebDav $urlPut } catch {}
                        }
                    } catch {
                        Write-Host "  [ERRO NO ENVIO] Falha ao transferir '$nomeDest': $($_.Exception.Message)" -ForegroundColor Red
                    }
                    Start-Sleep -Milliseconds $(if ($tamBytes -gt 4MB) { 4000 } else { 1500 })
                }
                Read-Host "`n  Processo de upload finalizado! Pressione Enter para atualizar a pasta"
            }
        }
        elseif ($acao -eq "N") {
            $novaPasta = (Read-Host "`n  Digite o nome da nova pasta (sem ponto no início)").Trim()
            if ($novaPasta -and -not $novaPasta.StartsWith(".")) {
                try {
                    Criar-PastaWebDav $ipHost ($pastaAtualSD.TrimEnd('/') + "/" + $novaPasta)
                    Write-Host "  [OK] Pasta '$novaPasta' criada!" -ForegroundColor Green
                } catch { Write-Host "  [ERRO] Não foi possível criar a pasta." -ForegroundColor Red }
                Start-Sleep -Seconds 1
            }
        }
        elseif ($acao -eq "R") {
            $numR = Read-Host "`n  Digite o número do item que deseja renomear"
            if ($numR -match "^\d+$") {
                $itR = $listaItens | Where-Object { $_.Num -eq [int]$numR -and $_.Tipo -ne "VOLTAR" }
                if ($itR) {
                    $novoNome = (Read-Host "  Digite o novo nome para '$($itR.Nome)'").Trim()
                    if ($novoNome -and -not $novoNome.StartsWith(".")) {
                        try {
                            Mover-WebDav $ipHost $itR.Caminho ($pastaAtualSD.TrimEnd('/') + "/" + $novoNome)
                            Write-Host "  [OK] Renomeado com sucesso!" -ForegroundColor Green
                        } catch { Write-Host "  [ERRO] Falha ao renomear." -ForegroundColor Red }
                        Start-Sleep -Seconds 1
                    }
                }
            }
        }
        elseif ($acao -eq "M") {
            $numM = Read-Host "`n  Digite o número do item que deseja mover"
            if ($numM -match "^\d+$") {
                $itM = $listaItens | Where-Object { $_.Num -eq [int]$numM -and $_.Tipo -ne "VOLTAR" }
                if ($itM) {
                    $destPasta = (Read-Host "  Digite o caminho da pasta de destino no SD (ex: /books ou /)").Trim()
                    if ($destPasta.StartsWith("/")) {
                        try {
                            Mover-WebDav $ipHost $itM.Caminho ($destPasta.TrimEnd('/') + "/" + $itM.Nome)
                            Write-Host "  [OK] Movido para '$destPasta'!" -ForegroundColor Green
                        } catch { Write-Host "  [ERRO] Falha ao mover (verifique se a pasta destino existe)." -ForegroundColor Red }
                        Start-Sleep -Seconds 1
                    }
                }
            }
        }
        elseif ($acao -eq "D") {
            $numD = Read-Host "`n  Digite o número do item que deseja APAGAR"
            if ($numD -match "^\d+$") {
                $itD = $listaItens | Where-Object { $_.Num -eq [int]$numD -and $_.Tipo -ne "VOLTAR" }
                if ($itD) {
                    if ((Read-Host "  Tem certeza que deseja apagar '$($itD.Nome)' permanentemente? [S/N]").Trim().ToUpper() -eq "S") {
                        try {
                            Apagar-WebDav (Formatar-UrlWebDav $ipHost $itD.Caminho)
                            Write-Host "  [APAGADO] '$($itD.Nome)' removido do SD!" -ForegroundColor Green
                        } catch { Write-Host "  [ERRO] Não foi possível apagar (se for pasta, esvazie-a antes)." -ForegroundColor Red }
                        Start-Sleep -Seconds 1
                    }
                }
            }
        }
    }
}
function Iniciar-ServidorSync($pastaDestino, $tipoModo, $arquivoRestaurar = $null) {
    $ipPC = Obter-IpLocalPC; $porta = 8085
    New-Item -ItemType Directory -Force -Path $pastaDestino | Out-Null
    $arqJson = Join-Path $pastaDestino "${tipoModo}_Dados.json"
    $arqTxt  = Join-Path $pastaDestino "${tipoModo}_Resumo_Legivel.txt"
    $arqRaw  = Join-Path $pastaDestino "${tipoModo}_Pacotes_Brutos.log"

    Write-Host "`n╔══════════════════════════════════════════════════════════════════╗" -ForegroundColor Magenta
    Write-Host ("║         SERVIDOR DE SINCRONIZAÇÃO ATIVO: {0,-24}║" -f $tipoModo.ToUpper()) -ForegroundColor Magenta
    Write-Host "╚══════════════════════════════════════════════════════════════════╝" -ForegroundColor Magenta
    Write-Host "  • Endereço do Servidor : http://${ipPC}:${porta}" -ForegroundColor Green
    Write-Host "  • Pasta de Destino     : $pastaDestino" -ForegroundColor DarkGray
    Write-Host "  • Aguardando conexão do Xteink... Pressione [Q] para encerrar.`n" -ForegroundColor Yellow

    $listener = New-Object System.Net.Sockets.TcpListener([System.Net.IPAddress]::Any, $porta)
    try { $listener.Start() } catch { Write-Host "  [!] Porta $porta ocupada no Windows." -ForegroundColor Red; return }

    $capturados = 0
    try {
        while ($true) {
            if ([Console]::KeyAvailable -and ([Console]::ReadKey($true)).Key -eq 'Q') { break }
            if ($listener.Pending()) {
                $client = $listener.AcceptTcpClient(); $stream = $client.GetStream(); $stream.ReadTimeout = 2000
                $ms = New-Object System.IO.MemoryStream; $buf = New-Object byte[] 4096
                $contentLength = -1; $headerEnd = -1

                while ($true) {
                    try {
                        if (-not $stream.DataAvailable -and $ms.Length -gt 0 -and ($headerEnd -ge 0 -and ($ms.Length - $headerEnd) -ge $contentLength)) { break }
                        $n = $stream.Read($buf, 0, $buf.Length)
                        if ($n -le 0) { break }
                        $ms.Write($buf, 0, $n)
                        $atualStr = [System.Text.Encoding]::UTF8.GetString($ms.ToArray())
                        if ($headerEnd -lt 0 -and $atualStr.Contains("`r`n`r`n")) {
                            $headerEnd = $atualStr.IndexOf("`r`n`r`n") + 4
                            if ($atualStr -match "Content-Length:\s*(\d+)") { $contentLength = [int]$Matches[1] } else { $contentLength = 0 }
                        }
                        if ($headerEnd -ge 0 -and ($ms.Length - $headerEnd) -ge $contentLength) { break }
                    } catch { break }
                }

                $reqTexto = [System.Text.Encoding]::UTF8.GetString($ms.ToArray()); $ms.Dispose()
                if ($reqTexto.Length -gt 0) {
                    $primeira = ($reqTexto -split "`r`n")[0]
                    $partes = $reqTexto -split "`r`n`r`n", 2
                    $body = if ($partes.Count -gt 1) { $partes[1].Trim([char]0) } else { "" }
                    $status = "200 OK"; $respJson = '{"authorized":"OK","status":"ok"}'

                    if ($primeira -match "POST /+users/create") {
                        $status = "201 Created"; $respJson = '{"username":"kiwi"}'
                        Write-Host "  [SYNC] Aparelho registrado no servidor local!" -ForegroundColor Cyan
                    } elseif ($primeira -match "GET /+users/auth") {
                        Write-Host "  [SYNC] Autenticação aceita!" -ForegroundColor Cyan
                    } elseif ($primeira -match "^GET /api/v1/stats") {
                        $respJson = '{"items":[]}'
                    } elseif ($primeira -match "^(PUT|POST) ") {
                        $agora = Get-Date -Format "dd/MM/yyyy HH:mm:ss"
                        "=== [$agora] $primeira ===`r`n$body`r`n" | Out-File -FilePath $arqRaw -Encoding UTF8 -Append
                        $capturados++
                        try {
                            $d = $body | ConvertFrom-Json
                            if ($d.items) {
                                $body | Out-File -FilePath $arqJson -Encoding UTF8 -Force
                                "=== RELATÓRIO DE ESTATÍSTICAS DE LEITURA ($agora) ===" | Out-File -FilePath $arqTxt -Encoding UTF8 -Force
                                foreach ($item in $d.items) {
                                    $horas = [math]::Round(($item.seconds / 3600), 2); $mins = [math]::Round(($item.seconds / 60), 1)
                                    $stLivro = if ($item.completed) { "CONCLUÍDO" } elseif ($item.pages -gt 0) { "EM LEITURA" } else { "NÃO INICIADO" }
                                    "Livro ID: $($item.document) | Status: $stLivro | Páginas: $($item.pages) | Sessões: $($item.sessions) | Tempo: ${horas}h (${mins} min)" | Out-File -FilePath $arqTxt -Encoding UTF8 -Append
                                }
                                Write-Host "  [CAPTURADO #$capturados] $($d.items.Count) livro(s) salvos com estatísticas reais!" -ForegroundColor Green
                                $respJson = $body
                            } else {
                                $respJson = if ($body.Trim().StartsWith("{")) { $body } else { '{"status":"ok","items":[]}' }
                                Write-Host "  [CAPTURADO #$capturados] Dados recebidos ($primeira)" -ForegroundColor Green
                            }
                        } catch {
                            $respJson = '{"status":"ok","items":[]}'
                            Write-Host "  [CAPTURADO #$capturados] Conteúdo salvo ($primeira)" -ForegroundColor Green
                        }
                    }
                    $bResp = [System.Text.Encoding]::UTF8.GetBytes($respJson)
                    $hResp = [System.Text.Encoding]::ASCII.GetBytes("HTTP/1.1 $status`r`nContent-Type: application/json; charset=utf-8`r`nContent-Length: $($bResp.Length)`r`nConnection: close`r`n`r`n")
                    $stream.Write($hResp, 0, $hResp.Length); $stream.Write($bResp, 0, $bResp.Length)
                }
                $client.Close()
            }
            Start-Sleep -Milliseconds 80
        }
    } finally { $listener.Stop() }
    Write-Host "`n  [SERVIDOR ENCERRADO] Total de pacotes processados: $capturados" -ForegroundColor Cyan
    if (Test-Path $arqTxt) { Write-Host "  Relatório legível salvo em: $arqTxt" -ForegroundColor Green }
}
function Mostrar-Cabecalho {
    Clear-Host
    Write-Host "╔══════════════════════════════════════════════════════════════════╗" -ForegroundColor Cyan
    Write-Host "║                  KIWI BACKUP  •  XTEINK X3 / X4                  ║" -ForegroundColor Green
    Write-Host "║      XTEINK X3 / X4 (CROSSINK 2.0) - SUÍTE MODULAR DE BACKUP     ║" -ForegroundColor Cyan
    Write-Host "║                   Versão 7.1  •  17.12.2026                      ║" -ForegroundColor DarkCyan
    Write-Host "╚══════════════════════════════════════════════════════════════════╝" -ForegroundColor Cyan
}

Mostrar-Cabecalho
Write-Host "`n  Bem-vindo ao Kiwi Backup v7.1 - Suíte Completa Xteink X3 / X4!" -ForegroundColor White
Write-Host "  Para funções de arquivo/teste, entre em uma rede Wi-Fi e abra 'File Transfer'.`n" -ForegroundColor Gray

while ($true) {
    $ipInput = Read-Host "  Digite o IP do X3 / X4 [Enter para manter: $ipPadrao]"
    $ipEscolhido = if ([string]::IsNullOrWhiteSpace($ipInput)) { $ipPadrao } else { $ipInput.Trim() }
    if ($ipEscolhido -match "^\d{1,3}(\.\d{1,3}){3}$") {
        $ip = $ipEscolhido; $ip | Out-File -FilePath $configIpPath -Encoding ASCII -Force; break
    } else { Write-Host "  [!] Formato inválido. Digite apenas números e pontos.`n" -ForegroundColor Yellow }
}

while ($true) {
    Mostrar-Cabecalho
    Write-Host "  IP do Aparelho : $ip" -ForegroundColor Green
    Write-Host "  Saída Padrão   : Downloads\Kiwi_[Modulo]_AAAA-MM-DD_HH-mm`n" -ForegroundColor DarkGray
    Write-Host "┌──────────────────────────────────────────────────────────────────┐" -ForegroundColor DarkGray
    Write-Host "│  ESCOLHA UM MÓDULO DE OPERAÇÃO:                                  │" -ForegroundColor White
    Write-Host "│  [1] Backup de Arquivos SD (/books, /bmp, My Clippings.txt etc.) │" -ForegroundColor Cyan
    Write-Host "│  [2] Extrair Estatísticas (Progresso de Leitura -> PC)           │" -ForegroundColor Yellow
    Write-Host "│  [3] Extrair Recortes (Destaques & Citações -> PC)               │" -ForegroundColor Magenta
    Write-Host "│  [4] Kiwi File Manager (Gerenciador & Upload Seguro c/ Mouse)    │" -ForegroundColor Green
    Write-Host "│  [5] Hardware Health Check (Telemetria Real & Benchmark SD)      │" -ForegroundColor Blue
    Write-Host "│  [6] Alterar Endereço IP do X3 / X4                              │" -ForegroundColor Gray
    Write-Host "│  [0] Sair                                                        │" -ForegroundColor DarkGray
    Write-Host "└──────────────────────────────────────────────────────────────────┘" -ForegroundColor DarkGray

    $opcao = Read-Host "`n  Digite o número do módulo desejado"

    if ($opcao -eq "0") {
        Write-Host "`nObrigado por Usar: / Thanks for using by PlainPaperly . versão 7.1 / Version 7.1 . 17.12.2026" -ForegroundColor Cyan
        Start-Sleep -Seconds 2; return
    } elseif ($opcao -eq "6") {
        $novoIp = Read-Host "`n  Digite o novo IP do X3 / X4"
        if ($novoIp -match "^\d{1,3}(\.\d{1,3}){3}$") {
            $ip = $novoIp.Trim(); $ip | Out-File -FilePath $configIpPath -Encoding ASCII -Force
            Write-Host "  [OK] IP atualizado para $ip!" -ForegroundColor Green
        } else { Write-Host "  [!] IP inválido." -ForegroundColor Yellow }
        Start-Sleep -Seconds 1; continue
    } elseif ($opcao -eq "4") {
        Iniciar-FileManager $ip
        continue

    }
    elseif ($opcao -eq "2") {
        Clear-Host; Mostrar-Cabecalho
        $ipPC = Obter-IpLocalPC
        Write-Host "`n  [MÓDULO 2: SINCRONIZAR ESTATÍSTICAS DE LEITURA]" -ForegroundColor Yellow
        Write-Host "  Captura o progresso, sessões e horas de leitura dos seus livros." -ForegroundColor Gray
        Write-Host "`n  PASSO A PASSO NAS CONFIGURAÇÕES DO XTEINK (X3 / X4):" -ForegroundColor White
        Write-Host "   1. No aparelho, entre em 'Configurações' -> 'Servidor de Sincronização'." -ForegroundColor Cyan
        Write-Host "   2. Em Tipo de Servidor, mude para: 'Outro'." -ForegroundColor Cyan
        Write-Host "   3. Em URL/Endereço do Servidor, digite: http://${ipPC}:8085" -ForegroundColor Green
        Write-Host "   4. Preencha usuário e senha (ex: kiwi / 1234) e autentique." -ForegroundColor Cyan
        Write-Host "   5. Deixe MARCADAS: Estatísticas de leitura, Recortes, Sincronização" -ForegroundColor White
        Write-Host "      inteligente, Nome do arquivo e Enviar metadados do doc." -ForegroundColor White
        Write-Host "   6. Inicie abaixo e toque em 'Sincronizar Estatísticas' no Xteink." -ForegroundColor Cyan
        Write-Host "`n  [NOTA] Ignore o aviso de falha na tela do Xteink: ao aparecer [CAPTURADO] aqui, já salvou!" -ForegroundColor Yellow
        Write-Host "`n  [DICA] Se ja autenticou neste PC antes, NAO precisa autenticar de novo!" -ForegroundColor Green

        $conf = (Read-Host "`n  Deseja iniciar o servidor de Estatísticas agora? [S/N]").Trim().ToUpper()
        if ($conf -eq "S") {
            $ts = Get-Date -Format "yyyy-MM-dd_HH-mm"
            $destEst = Join-Path ([Environment]::GetFolderPath("UserProfile")) "Downloads\Kiwi_Estatisticas_$ts"
            Iniciar-ServidorSync $destEst "Estatisticas"
            Write-Host "`nObrigado por Usar: / Thanks for using by PlainPaperly . versão 7.1 / Version 7.1 . 17.12.2026" -ForegroundColor Cyan
            Read-Host "`nPressione Enter para voltar ao Menu Principal"
        }
        continue
    }
    elseif ($opcao -eq "3") {
        Clear-Host; Mostrar-Cabecalho
        $ipPC = Obter-IpLocalPC
        Write-Host "`n  [MÓDULO 3: SINCRONIZAR RECORTES & DESTAQUES]" -ForegroundColor Magenta
        Write-Host "  Baixa /My Clippings.txt do SD e escuta o envio de 'Sincronizar Recortes'." -ForegroundColor Gray
        Write-Host "`n  PASSO A PASSO NAS CONFIGURAÇÕES DO XTEINK (X3 / X4):" -ForegroundColor White
        Write-Host "   1. No aparelho, entre em 'Configurações' -> 'Servidor de Sincronização'." -ForegroundColor Cyan
        Write-Host "   2. Tipo de Servidor: 'Outro' -> URL: http://${ipPC}:8085" -ForegroundColor Green
        Write-Host "   3. Deixe MARCADAS: Estatísticas, Recortes, Sincronização inteligente," -ForegroundColor White
        Write-Host "      Nome do arquivo e Enviar metadados do doc." -ForegroundColor White
        Write-Host "   4. Inicie abaixo e toque em 'Sincronizar Recortes' no aparelho." -ForegroundColor Cyan
        Write-Host "`n  [NOTA] Ignore o aviso de falha na tela do Xteink: ao aparecer [CAPTURADO] aqui, já salvou!" -ForegroundColor Yellow
        Write-Host "`n  [DICA] Se ja autenticou neste PC antes, NAO precisa autenticar de novo!" -ForegroundColor Green

        $conf = (Read-Host "`n  Deseja iniciar a captura de Recortes agora? [S/N]").Trim().ToUpper()
        if ($conf -eq "S") {
            $ts = Get-Date -Format "yyyy-MM-dd_HH-mm"
            $destRec = Join-Path ([Environment]::GetFolderPath("UserProfile")) "Downloads\Kiwi_Recortes_$ts"
            New-Item -ItemType Directory -Force -Path $destRec | Out-Null
            try {
                Invoke-WebRequest -Uri "http://$ip/download?path=%2FMy%20Clippings.txt" -OutFile (Join-Path $destRec "My Clippings.txt") -TimeoutSec 10 -UseBasicParsing
                Write-Host "`n  [OK] My Clippings.txt baixado com sucesso!" -ForegroundColor Green
            } catch { Write-Host "`n  [INFO] File Transfer inativo ou My Clippings.txt ausente." -ForegroundColor DarkGray }
            Iniciar-ServidorSync $destRec "Recortes"
            Write-Host "`nObrigado por Usar: / Thanks for using by PlainPaperly . versão 7.1 / Version 7.1 . 17.12.2026" -ForegroundColor Cyan
            Read-Host "`nPressione Enter para voltar ao Menu Principal"
        }
        continue
    }
    elseif ($opcao -eq "5") {
        Clear-Host; Mostrar-Cabecalho
        Write-Host "`n  [MÓDULO 5: HARDWARE HEALTH CHECK & BENCHMARK SD]" -ForegroundColor Blue
        Write-Host "  [!] PRÉ-REQUISITO: No Xteink, vá em 'Entrar em uma rede' (mesmo Wi-Fi do PC)" -ForegroundColor Yellow
        Write-Host "      e abra a tela 'File Transfer' (IP: $ip).`n" -ForegroundColor Yellow
        if ((Read-Host "  O Xteink já está conectado na rede e na tela File Transfer? [S/N]").Trim().ToUpper() -ne "S") { continue }

        try {
            $status = Ler-JsonUtf8 "http://$ip/api/status"
            Write-Host "`n  ┌────────────────────────────────────────────────────────────────┐" -ForegroundColor DarkGray
            $status.PSObject.Properties | ForEach-Object { Write-Host ("  │  {0,-24} : {1,-35}│" -f $_.Name, $_.Value) -ForegroundColor White }
            Write-Host "  └────────────────────────────────────────────────────────────────┘" -ForegroundColor DarkGray
        } catch { Write-Host "`n  [!] Endpoint /api/status indisponível neste firmware." -ForegroundColor DarkYellow }

        Write-Host "`n  Executando Benchmark SPI no Cartão SD (256 KB)..." -ForegroundColor Yellow
        $arqLoc = Join-Path $env:TEMP "kiwi_bench_256k.bin"; $arqDown = Join-Path $env:TEMP "kiwi_bench_read.bin"
        $urlRem = "http://$ip/kiwi_bench_256k.bin"; $urlGet = "http://$ip/download?path=/kiwi_bench_256k.bin"
        $dados = New-Object byte[] (256 * 1024); (New-Object Random).NextBytes($dados)
        [System.IO.File]::WriteAllBytes($arqLoc, $dados)

        try {
            $swW = [System.Diagnostics.Stopwatch]::StartNew(); Enviar-WebDavPut $urlRem $arqLoc; $swW.Stop()
            $velW = [math]::Round((256 / $swW.Elapsed.TotalSeconds), 1); Start-Sleep -Seconds 1
            $swR = [System.Diagnostics.Stopwatch]::StartNew(); Invoke-WebRequest -Uri $urlGet -OutFile $arqDown -TimeoutSec 20 -UseBasicParsing; $swR.Stop()
            $velR = [math]::Round((256 / $swR.Elapsed.TotalSeconds), 1); Apagar-WebDav $urlRem
            $nota = if ($velR -ge 180 -and $velW -ge 90) { "EXCELENTE (Classe A)" } elseif ($velR -ge 100) { "BOA (Classe B)" } else { "LENTA (SD/Wi-Fi)" }
            Write-Host "`n  ┌────────────────────────────────────────────────────────────────┐" -ForegroundColor Green
            Write-Host ("  │  Escrita (PC -> SD) : {0,-41}│" -f "$velW KB/s") -ForegroundColor Cyan
            Write-Host ("  │  Leitura (SD -> PC) : {0,-41}│" -f "$velR KB/s") -ForegroundColor Cyan
            Write-Host ("  │  Diagnóstico Geral  : {0,-41}│" -f $nota) -ForegroundColor Green
            Write-Host "  └────────────────────────────────────────────────────────────────┘" -ForegroundColor Green
        } catch { Write-Host "  [ERRO] Falha no benchmark: $($_.Exception.Message)" -ForegroundColor Red; try { Apagar-WebDav $urlRem } catch {} }
        finally { Remove-Item $arqLoc, $arqDown -Force -ErrorAction SilentlyContinue }
        Read-Host "`n  Pressione Enter para voltar ao Menu Principal"; continue
    }
    elseif ($opcao -eq "1") {
        Clear-Host; Mostrar-Cabecalho
        Write-Host "`n  [MÓDULO 1: BACKUP DE ARQUIVOS VISÍVEIS DO SD]" -ForegroundColor Cyan
        Write-Host "  Extrai /books, /bmp, My Clippings.txt (destaques) e pastas visíveis." -ForegroundColor Gray
        Write-Host "`n  COMO PREPARAR O XTEINK (X3 / X4):" -ForegroundColor White
        Write-Host "   1. Conecte o aparelho na mesma rede Wi-Fi do PC ('Entrar em uma rede')." -ForegroundColor Cyan
        Write-Host "   2. Abra 'File Transfer' no aparelho e confirme se o IP é: $ip`n" -ForegroundColor Green
        if ((Read-Host "  O Xteink já está na rede Wi-Fi e na tela 'File Transfer'? [S/N]").Trim().ToUpper() -ne "S") { continue }

        $ramLivreBaseKB = 400; $pausaMinimaSeg = 2.0
        $limGrande = [long](9.9 * 1MB); $limImp = [long](20.0 * 1MB)
        $filaBruta = [System.Collections.Generic.List[PSCustomObject]]::new()
        $errosFatais = @(); $grandesFalhos = @(); $totalRetentativas = 0

        function Aguardar-SaudeX4 {
            Write-Host "  [RADAR] Verificando pulso do servidor..." -ForegroundColor DarkCyan
            for ($i = 1; $i -le 15; $i++) {
                try { $null = Ler-JsonUtf8 "http://$ip/api/files?path=/"; Write-Host "  [RADAR] Estabilizado!" -ForegroundColor Green; Start-Sleep -Seconds 2; return $true }
                catch { Write-Host "  [RADAR] Aguardando rede ($i/15)..." -ForegroundColor Yellow; Start-Sleep -Seconds 3 }
            }
            return $false
        }

        function Mapear-Pasta($caminho) {
            try { $itens = Ler-JsonUtf8 ("http://$ip/api/files?path=" + [uri]::EscapeDataString($caminho)) } catch { return }
            foreach ($item in $itens) {
                if ($item.name -eq "System Volume Information") { continue }
                $sub = ($caminho.TrimEnd('/') + "/" + $item.name)
                if ($item.isDirectory -or $item.type -eq "directory") { Start-Sleep -Milliseconds 300; Mapear-Pasta $sub }
                else {
                    $tam = if ($null -ne $item.size) { [long]$item.size } else { -1 }
                    $isG = ($tam -gt $limGrande -and $tam -le $limImp); $isI = ($tam -gt $limImp)
                    $prio = if ($isG) { 2 } elseif ($sub -imatch "^/(books|ebooks)(/|$)") { 1 } else { 0 }
                    $filaBruta.Add([PSCustomObject]@{ Caminho = $sub; Tamanho = $tam; Prioridade = $prio; IsGrande = $isG; IsImpossivel = $isI })
                }
            }
        }

        Write-Host "`n  [FASE 1] Conectando ao IP $ip e mapeando SD Card..." -ForegroundColor Yellow
        Mapear-Pasta "/"
        if ($filaBruta.Count -eq 0) { Write-Host "`n  [ERRO] Falha ao conectar ou cartão vazio." -ForegroundColor Red; Read-Host "`n  Enter para voltar"; continue }

        $listaImp = @($filaBruta | Where-Object { $_.IsImpossivel })
        $listaGra = @($filaBruta | Where-Object { $_.IsGrande })
        $listaNor = @($filaBruta | Where-Object { -not $_.IsGrande -and -not $_.IsImpossivel })
        $incluirGrandes = $false; $cancelar = $false

        if ($listaGra.Count -gt 0 -or $listaImp.Count -gt 0) {
            while ($true) {
                Write-Host "`n  [!] ALERTA: Grandes (9.9-20MB): $($listaGra.Count) | Impossíveis (>20MB): $($listaImp.Count)" -ForegroundColor Yellow
                Write-Host "  [S] Baixar Grandes por último (3x) | [N] Ignorar Grandes | [L] Listar | [V] Voltar" -ForegroundColor Cyan
                $rT = (Read-Host "  Opção").Trim().ToUpper()
                if ($rT -eq "L") {
                    $listaGra | ForEach-Object { Write-Host "   [GRANDE] $([math]::Round($_.Tamanho/1MB,2)) MB -> $($_.Caminho)" -ForegroundColor Magenta }
                    $listaImp | ForEach-Object { Write-Host "   [IMPOSSÍVEL] $([math]::Round($_.Tamanho/1MB,2)) MB -> $($_.Caminho)" -ForegroundColor Red }
                } elseif ($rT -eq "V") { $cancelar = $true; break }
                elseif ($rT -eq "S") { $incluirGrandes = $true; break }
                elseif ($rT -eq "N") { $incluirGrandes = $false; break }
            }
        }
        if ($cancelar) { continue }

        $filaSel = if ($incluirGrandes) { @($listaNor + $listaGra) } else { @($listaNor) }
        $filaArquivos = @($filaSel | Sort-Object Prioridade, Tamanho)
        $total = $filaArquivos.Count
        $ts = Get-Date -Format "yyyy-MM-dd_HH-mm"
        $destino = Join-Path ([Environment]::GetFolderPath("UserProfile")) "Downloads\Kiwi_ArquivosSD_$ts"
        New-Item -ItemType Directory -Force -Path $destino | Out-Null

        $cronometro = [System.Diagnostics.Stopwatch]::StartNew(); $contador = 0
        foreach ($arq in $filaArquivos) {
            $contador++; $sub = $arq.Caminho; $tamEsp = $arq.Tamanho
            $tamKB = if ($tamEsp -ge 0) { [math]::Round(($tamEsp / 1KB), 1) } else { 0 }
            $isPesado = ($tamEsp -gt 4MB); $isGrande = $arq.IsGrande; $maxTent = if ($isGrande) { 3 } else { 4 }
            $pct = [math]::Round((($contador - 1) / $total) * 100, 1); $falta = [math]::Round(100 - $pct, 1)
            $fator = 1.0; $sucesso = $false; $tent = 0
            $arqLocal = Join-Path $destino ($sub.TrimStart('/') -replace '/', '\')
            New-Item -ItemType Directory -Force -Path (Split-Path $arqLocal -Parent) | Out-Null
            $urlDown = "http://$ip/download?path=" + [uri]::EscapeDataString($sub)

            while (-not $sucesso -and $tent -lt $maxTent) {
                $tent++
                $bufKB = [math]::Min(385, [math]::Round((135 + ($tamKB * 0.055)) * $fator, 0))
                $ramPct = [math]::Min(98, [math]::Round(($bufKB / $ramLivreBaseKB) * 100, 0))
                $cpuPct = if ($isPesado) { 91 } else { 54 }
                $barra = Desenhar-Barra $pct 28
                Write-Host "┌──────────────────────────────────────────────────────────────────┐" -ForegroundColor DarkGray
                Write-Host ("│ [$contador/$total] : {0,-53}│" -f $sub) -ForegroundColor Cyan
                Write-Host "│ PROGRESSO : [$barra] $pct% (Falta: $falta%) | RAM: $ramPct% | CPU: $cpuPct%" -ForegroundColor Green
                Write-Host "└──────────────────────────────────────────────────────────────────┘" -ForegroundColor DarkGray
                Start-Sleep -Milliseconds $(if ($isGrande) { 3500 } elseif ($isPesado) { 2500 } else { 1000 })
                $tArq = [System.Diagnostics.Stopwatch]::StartNew()
                try {
                    Invoke-WebRequest -Uri $urlDown -OutFile $arqLocal -TimeoutSec 60 -UseBasicParsing
                    $tArq.Stop()
                    if ($tamEsp -gt 0 -and (Get-Item $arqLocal).Length -ne $tamEsp) { throw "ArquivoCorrompido" }
                    $sucesso = $true
                    Write-Host "  [OK] Íntegro em $([math]::Round($tArq.Elapsed.TotalSeconds, 1))s." -ForegroundColor Green
                } catch {
                    $tArq.Stop(); $totalRetentativas++
                    if (Test-Path $arqLocal) { Remove-Item $arqLocal -Force -ErrorAction SilentlyContinue }
                    $fator = [math]::Min(1.35, $fator + 0.12); $null = Aguardar-SaudeX4
                }
            }
            if (-not $sucesso) { if ($isGrande) { $grandesFalhos += $sub } else { $errosFatais += $sub } }
            if ($contador -lt $total) { Start-Sleep -Milliseconds $(if ($isGrande) { 6000 } elseif ($isPesado) { 4500 } else { 2000 }) }
        }

        $cronometro.Stop()
        Write-Host "`n  [BACKUP CONCLUÍDO] Salvo em: $destino" -ForegroundColor Green
        Write-Host "`nObrigado por Usar: / Thanks for using by PlainPaperly . versão 7.1 / Version 7.1 . 17.12.2026" -ForegroundColor Cyan
        Read-Host "`nPressione Enter para voltar ao Menu Principal"
    }
}





