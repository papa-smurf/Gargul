local L = Gargul_L;

--[[ CHAT MESSAGES ]]
L.CHAT = {
    --[[ deDE ]]
    deDE = {
        ["Gargul Master Loot: %s goes to %s, picked at random out of %d players"] = "Gargul Plündermeister: %s geht an %s, zufällig aus %d Spielern gewählt",
        ["Gargul Master Loot: %s wasn't assigned in time, %s keeps it"] = "Gargul Plündermeister: %s wurde nicht rechtzeitig zugewiesen, %s behält ihn",
        ["Pass"] = "Passt",
        ["I'm using Gargul to distribute loot. It makes rolling easier so be sure to try it out!"] = "Ich verteile die Beute mit Gargul. Das macht das Würfeln einfacher, probier es unbedingt aus!",

        --[[ BAG CHECK ]]
        ["Missing %s: %s"] = "%s fehlt bei: %s", -- First %s = item, second %s is a list of players
        ["No bag check answer from: %s"] = "Keine Antwort auf die Taschenprüfung von: %s",

        --[[ VERSION CHECK ]]
        ["Gargul missing for:"] = "Gargul fehlt bei:",
        ["Gargul outdated for:"] = "Gargul veraltet bei:",
        ["The following players were offline:"] = "Folgende Spieler waren offline:",

        --[[ ITEM AWARDED ]]
        ["%s was awarded to %s. Congrats!"] = "%s wurde an %s vergeben. Glückwunsch!",
        ["%s was awarded to %s for %s points. Congrats!"] = "%s wurde an %s vergeben, für %s Punkte. Glückwunsch!",
        ["%s was awarded to %s for %s. Congrats!"] = "%s wurde an %s vergeben, für %s. Glückwunsch!",
        [" %s now has +%s"] = " %s hat jetzt +%s",

        --[[ TRADE DETAILS ]]
        ["I gave %s to %s"] = "Ich habe %s an %s gegeben",
        ["I deleted a gold trade in which I gave %s to %s"] = "Ich habe einen Goldhandel gelöscht, bei dem ich %s an %s gegeben habe",
        ["I restored a gold trade in which I gave %s to %s"] = "Ich habe einen Goldhandel wiederhergestellt, bei dem ich %s an %s gegeben habe",
        ["I received %s from %s"] = "Ich habe %s von %s erhalten",
        ["I deleted a gold trade in which I received %s from %s"] = "Ich habe einen Goldhandel gelöscht, bei dem ich %s von %s erhalten habe",
        ["I restored a gold trade in which I received %s from %s"] = "Ich habe einen Goldhandel wiederhergestellt, bei dem ich %s von %s erhalten habe",

        --[[ TRADE TIME ]]
        ["I have the following items left to trade"] = "Ich habe noch folgende Gegenstände zum Handeln übrig",
        ["%s [BoE]"] = "%s [BoE]",

        --[[ BOOSTED ROLLS ]]
        ["Your %s roll is /rnd %d-%d%s"] = "Dein %s-Wurf ist /rnd %d-%d%s",
        ["Player %s's %s roll is /rnd %d-%d%s"] = "Spieler %s, %s-Wurf: /rnd %d-%d%s",
        ["(default)"] = "(Standard)",

        --[[ PLUS ONES ]]
        ["+"] = "+",
        ["Your +1 total is %d"] = "Deine +1-Summe ist %d",
        ["Player %s's +1 total is %d"] = "Die +1-Summe von %s ist %d",

        --[[ GDKP ]]
        ["I owe you %s. Enjoy!"] = "Ich schulde dir %s. Viel Spaß!",
        ["You owe me %s. Thank you!"] = "Du schuldest mir %s. Danke!",
        ["Pot was updated, it now holds %s"] = "Pot aktualisiert, er enthält jetzt %s",
        ["Pot was updated after deleting an auction, it now holds %s"] = "Pot nach dem Löschen einer Auktion aktualisiert, er enthält jetzt %s",
        ["Pot was updated after restoring an auction, it now holds %s"] = "Pot nach dem Wiederherstellen einer Auktion aktualisiert, er enthält jetzt %s",
        ["I removed %s awarded to %s for %s"] = "Ich habe %s entfernt, das an %s für %s vergeben wurde",
        ["I restored %s awarded to %s for %s"] = "Ich habe %s wiederhergestellt, das an %s für %s vergeben wurde",
        ["I removed %s from the pot"] = "Ich habe %s aus dem Pot entfernt",
        ["I added %s back to the pot"] = "Ich habe %s wieder in den Pot gelegt",
        ["The pot now holds %s"] = "Der Pot enthält jetzt %s",
        ["%s is the highest bidder - %s"] = "%s bietet am meisten - %s",
        ["Final Call on %s: %s seconds left to bid!"] = "Letzter Aufruf für %s: Noch %s Sekunden zum Bieten!",
        ["Bid denied, the minimum bid is %s"] = "Gebot abgelehnt, das Mindestgebot beträgt %s",
        ["Bid on %s. Minimum is %s - increment is %s. Use raid chat!"] = "Gebote auf %s. Minimum: %s - Schritt: %s. Bitte im Schlachtzugschat bieten!",
        ["Stop your bids!"] = "Keine Gebote mehr!",
        ["%s seconds to bid"] = "%s Sekunden zum Bieten",
        ["Total Pot: %s"] = "Gesamtpot: %s",
        ["Base cut: %s"] = "Basisanteil: %s",

        --[[ MULTIAUCTION ]]
        ["I started a bidding session. Can't see it? Make sure to download/update Gargul!"] = "Ich habe eine Auktion gestartet. Siehst du sie nicht? Lade Gargul herunter bzw. aktualisiere es!",
        ["I resumed a previous bidding session, double check your bids!"] = "Ich habe eine frühere Auktion fortgesetzt, prüft eure Gebote!",
        ["I added %s item(s) to the auction for a total of %s"] = "Ich habe %s Gegenstand/Gegenstände zur Auktion hinzugefügt, insgesamt %s",
        ["Multi-auction finished. The pot now holds %s"] = "Mehrfachauktion beendet. Der Pot enthält jetzt %s",

        --[[ SOFTRES ]]
        ["You reserved %s"] = "Du hast %s reserviert", -- %s is a summary of all items or the ["%s (%sx)"] format (if more than 1 reserve)
        ["%s (%sx)"] = "%s (%sx)", -- First %s = item, second %s is times reserved if higher than 1
        ["It seems like you didn't soft-reserve anything yet, check the soft-res sheet or ask your loot master"] = "Du hast anscheinend noch nichts soft-reserviert. Schau in die SR-Liste oder frag deinen Plündermeister",
        ["%s (This item is hard-reserved!)"] = "%s (Dieser Gegenstand ist hart reserviert!)",
        ["Reserved by: %s"] = "Reserviert von: %s",
        ["Missing soft-reserves from: %s"] = "Fehlende Soft-Reserves von: %s",
        ["You only reserved %s of %s items, add the rest on softres.it"] = "Du hast nur %s von %s Gegenständen reserviert, füge den Rest auf softres.it hinzu",
        ["I just imported soft-reserves into Gargul. Whisper !sr to double-check your reserves!"] = "Ich habe gerade die Soft-Reserves in Gargul importiert. Flüstere mir !sr, um deine Reservierungen zu prüfen!",

        --[[ THATSMYBIS ]]
        ["TMB Wishlist: %s"] = "TMB-Wunschliste: %s",
        ["%s Priority: %s"] = "%s Priorität: %s", -- First %s can be TMB/DFT/CPR

        --[[ PACKMULE ]]
        ["%s was set as disenchanter"] = "%s wurde als Entzauberer festgelegt",
        ["%s will be disenchanted by %s"] = "%s wird von %s entzaubert",

        --[[ ROLLING ]]
        ["You have %s seconds to roll on %s"] = "Du hast %s Sekunden, um auf %s zu würfeln",
        ["Stop your rolls!"] = "Nicht mehr würfeln!",
        ["%s seconds to roll"] = "%s Sekunden zum Würfeln",
        ["This item was reserved by: %s"] = "Dieser Gegenstand wurde reserviert von: %s",
        ["These players have the highest %s prio: %s"] = "Diese Spieler haben die höchste %s-Prio: %s", -- First %s can be TMB/DFT/CPR

        --[[ TradeWindow / Trade ]]
        ["I tried to trade you, but was unsuccessful - trade me for ${item} asap!"] = "Ich habe versucht, mit dir zu handeln, aber es hat nicht geklappt - handle bitte schnellstmöglich mit mir für ${item}!",
        ["%s to %s"] = "%s an %s",
        ["to %s"] = "an %s",
        ["I gave %s"] = "Ich habe %s gegeben",
        ["I gave %s to %s"] = "Ich habe %s an %s gegeben",
        ["I gave %sx%s"] = "Ich habe %sx%s gegeben", -- I gave [item]x3
        ["I enchanted %s with %s for %s"] = "Ich habe %s mit %s für %s verzaubert",
        ["I enchanted %s with %s for %s and gave %s"] = "Ich habe %s mit %s für %s verzaubert und %s gegeben",
        ["I enchanted %s with %s for %s and received %s"] = "Ich habe %s mit %s für %s verzaubert und %s erhalten",
        ["to %s and enchanted their %s with %s"] = "an %s und dessen %s mit %s verzaubert",
        ["%s to %s and enchanted their %s with %s"] = "%s an %s und dessen %s mit %s verzaubert",
        ["%s enchanted my %s with %s"] = "%s hat mein %s mit %s verzaubert",
        ["%s enchanted my %s with %s and gave me %s"] = "%s hat mein %s mit %s verzaubert und mir %s gegeben",
        ["%s enchanted my %s with %s for %s"] = "%s hat mein %s mit %s für %s verzaubert",
        ["%s enchanted my %s with %s and I enchanted their %s with %s"] = "%s hat mein %s mit %s verzaubert und ich habe sein %s mit %s verzaubert",
        ["%s enchanted my %s with %s and I enchanted their %s with %s. I also gave him %s"] = "%s hat mein %s mit %s verzaubert und ich habe sein %s mit %s verzaubert. Ich habe außerdem %s gegeben",
        ["%s enchanted my %s with %s and gave me %s. I enchanted their %s with %s"] = "%s hat mein %s mit %s verzaubert und mir %s gegeben. Ich habe sein %s mit %s verzaubert",
        ["%s from %s"] = "%s von %s",
        ["from %s"] = "von %s",
        ["I received %s"] = "Ich habe %s erhalten",
        ["I received %s from %s"] = "Ich habe %s von %s erhalten",
        ["I received %sx%s"] = "Ich habe %sx%s erhalten", -- I gave [item]x3
        ["from %s and got my %s enchanted with %s"] = "von %s und mein %s wurde mit %s verzaubert",
        ["%s from %s and got my %s enchanted with %s"] = "%s von %s und mein %s wurde mit %s verzaubert",

        --[[ AWARD ]]
        ["Random winner for %s selected (%s)"] = "Zufälliger Gewinner für %s ausgewählt (%s)", -- First %s is item, second %s is player,
        [" (LC votes: %s)"] = " (LC-Stimmen: %s)",
        ["Gargul Master Loot: %s rolled %s on %s instead of passing"] = "Gargul Plündermeister: %s hat %s auf %s gewürfelt, statt zu passen",
        ["Hi ${player}, your ${cut} cut has arrived! - Gargul"] = "Hi ${player}, dein Anteil von ${cut} ist angekommen! - Gargul",
    },

    --[[ zhCN
        These translations where provided by
        - Skywardpixel
        - Takaqiao
    ]]
    zhCN = {
        ["Gargul Master Loot: %s goes to %s, picked at random out of %d players"] = "Gargul 拾取分配：%s 分给 %s，从 %d 名玩家中随机选出",
        ["Gargul Master Loot: %s wasn't assigned in time, %s keeps it"] = "Gargul 拾取分配：%s 未及时分配，由 %s 获得",
        ["Pass"] = "放弃",
        ["I'm using Gargul to distribute loot. It makes rolling easier so be sure to try it out!"] = "我正在使用 Gargul 分发战利品。它让Roll点更轻松，快来试试吧！",

        --[[ BAG CHECK ]]
        ["Missing %s: %s"] = "缺少 %s：%s", -- First %s = item, second %s is a list of players
        ["No bag check answer from: %s"] = "未回应背包检查：%s",

        --[[ VERSION CHECK ]]
        ["Gargul missing for:"] = "未安装 Gargul：",
        ["Gargul outdated for:"] = "Gargul 版本过旧：",
        ["The following players were offline:"] = "以下玩家离线：",

        --[[ ITEM AWARDED ]]
        ["%s was awarded to %s. Congrats!"] = "%s 已分配给 %s。恭喜！",
        ["%s was awarded to %s for %s points. Congrats!"] = "%s 已分配给 %s，花费 %s 积分。恭喜！",
        ["%s was awarded to %s for %s. Congrats!"] = "%s 已分配给 %s，价格 %s。恭喜！",
        [" %s now has +%s"] = "%s 当前为 +%s",

        --[[ TRADE DETAILS ]]
        ["I gave %s to %s"] = "我把 %s 给了 %s",
        ["I deleted a gold trade in which I gave %s to %s"] = "我删除了一笔金币交易（我给了 %s 给 %s）",
        ["I restored a gold trade in which I gave %s to %s"] = "我恢复了一笔金币交易（我给了 %s 给 %s）",
        ["I received %s from %s"] = "我收到了 %s，来自 %s",
        ["I deleted a gold trade in which I received %s from %s"] = "我删除了一笔金币交易（我从 %s 收到 %s）",
        ["I restored a gold trade in which I received %s from %s"] = "我恢复了一笔金币交易（我从 %s 收到 %s）",

        --[[ TRADE TIME ]]
        ["I have the following items left to trade"] = "我还有以下物品待交易",
        ["%s [BoE]"] = "%s [装绑]",

        --[[ BOOSTED ROLLS ]]
        ["Your %s roll is /rnd %d-%d%s"] = "你的 %s Roll点为 /rnd %d-%d%s",
        ["Player %s's %s roll is /rnd %d-%d%s"] = "玩家 %s 的 %s Roll点为 /rnd %d-%d%s",
        ["(default)"] = "（默认）",

        --[[ PLUS ONES ]]
        ["+"] = "+",
        ["Your +1 total is %d"] = "你的 +1 总数为 %d",
        ["Player %s's +1 total is %d"] = "玩家 %s 的 +1 总数为 %d",

        --[[ GDKP ]]
        ["I owe you %s. Enjoy!"] = "我欠你 %s。请收好！",
        ["You owe me %s. Thank you!"] = "你欠我 %s。谢谢！",
        ["Pot was updated, it now holds %s"] = "底池已更新，现有 %s",
        ["Pot was updated after deleting an auction, it now holds %s"] = "删除拍卖后底池已更新，现有 %s",
        ["Pot was updated after restoring an auction, it now holds %s"] = "恢复拍卖后底池已更新，现有 %s",
        ["I removed %s awarded to %s for %s"] = "我撤销了 %s 的分配（获得者 %s，价格 %s）",
        ["I restored %s awarded to %s for %s"] = "我恢复了 %s 的分配（获得者 %s，价格 %s）",
        ["I removed %s from the pot"] = "我已从底池中扣除 %s",
        ["I added %s back to the pot"] = "我已将 %s 加回底池",
        ["The pot now holds %s"] = "底池现有 %s",
        ["%s is the highest bidder - %s"] = "%s 是最高出价者 - %s",
        ["Final Call on %s: %s seconds left to bid!"] = "%s 最后叫价：还剩 %s 秒出价！",
        ["Bid denied, the minimum bid is %s"] = "出价被拒绝，最低出价为 %s",
        ["Bid on %s. Minimum is %s - increment is %s. Use raid chat!"] = "%s 开始竞拍。起拍价 %s，加价幅度 %s。请在团队聊天中出价！",
        ["Stop your bids!"] = "停止出价！",
        ["%s seconds to bid"] = "%s 秒内出价",
        ["Total Pot: %s"] = "总底池：%s",
        ["Base cut: %s"] = "基础分成：%s",

        --[[ MULTIAUCTION ]]
        ["I started a bidding session. Can't see it? Make sure to download/update Gargul!"] = "我开始了竞拍。看不到？请确保下载/更新 Gargul！",
        ["I resumed a previous bidding session, double check your bids!"] = "我恢复了之前的竞拍，请再次确认你的出价！",
        ["I added %s item(s) to the auction for a total of %s"] = "我已将 %s 件物品加入拍卖，总价 %s",
        ["Multi-auction finished. The pot now holds %s"] = "批量拍卖已结束。底池现有 %s",

        --[[ SOFTRES ]]
        ["You reserved %s"] = "你预定了 %s", -- %s is a summary of all items or the ["%s (%sx)"] format (if more than 1 reserve)
        ["%s (%sx)"] = "%s (%sx)", -- First %s = item, second %s is times reserved if higher than 1
        ["It seems like you didn't soft-reserve anything yet, check the soft-res sheet or ask your loot master"] = "你似乎还没有软预定任何物品，请查看软预定表或询问分配者",
        ["%s (This item is hard-reserved!)"] = "%s（该物品已被硬预定！）",
        ["Reserved by: %s"] = "预定者：%s",
        ["Missing soft-reserves from: %s"] = "缺少软预定的玩家：%s",
        ["You only reserved %s of %s items, add the rest on softres.it"] = "你只预定了 %s / %s 件物品，请到 softres.it 补全剩余的预定",
        ["I just imported soft-reserves into Gargul. Whisper !sr to double-check your reserves!"] = "我刚把软预定导入了 Gargul。密语 !sr 可核对你的预定！",

        --[[ THATSMYBIS ]]
        ["TMB Wishlist: %s"] = "TMB 愿望清单：%s",
        ["%s Priority: %s"] = "%s 优先级：%s", -- First %s can be TMB/DFT/CPR

        --[[ PACKMULE ]]
        ["%s was set as disenchanter"] = "%s 已被设为分解者",
        ["%s will be disenchanted by %s"] = "%s 将由 %s 分解",

        --[[ ROLLING ]]
        ["You have %s seconds to roll on %s"] = "你有 %s 秒时间对 %s Roll点",
        ["Stop your rolls!"] = "停止Roll点！",
        ["%s seconds to roll"] = "%s 秒内Roll点",
        ["This item was reserved by: %s"] = "该物品被以下玩家预定：%s",
        ["These players have the highest %s prio: %s"] = "以下玩家的 %s 优先级最高：%s", -- First %s can be TMB/DFT/CPR

        --[[ TradeWindow / Trade ]]
        ["I tried to trade you, but was unsuccessful - trade me for ${item} asap!"] = "我尝试与你交易但未成功，请尽快与我交易 ${item}！",
        ["%s to %s"] = "%s 给 %s",
        ["to %s"] = "给 %s",
        ["I gave %s"] = "我给了 %s",
        ["I gave %s to %s"] = "我把 %s 给了 %s",
        ["I gave %sx%s"] = "我给了 %sx%s", -- I gave [item]x3
        ["I enchanted %s with %s for %s"] = "我为 %s 附魔：%s（给 %s）",
        ["I enchanted %s with %s for %s and gave %s"] = "我为 %s 附魔：%s（给 %s），并给了 %s",
        ["I enchanted %s with %s for %s and received %s"] = "我为 %s 附魔：%s（给 %s），并收到了 %s",
        ["to %s and enchanted their %s with %s"] = "给 %s，并为其 %s 附魔了 %s",
        ["%s to %s and enchanted their %s with %s"] = "%s 给 %s，并为其 %s 附魔了 %s",
        ["%s enchanted my %s with %s"] = "%s 为我的 %s 附魔了 %s",
        ["%s enchanted my %s with %s and gave me %s"] = "%s 为我的 %s 附魔了 %s，并给了我 %s",
        ["%s enchanted my %s with %s for %s"] = "%s 为我的 %s 附魔了 %s，收费 %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s"] = "%s 为我的 %s 附魔了 %s，我也为其 %s 附魔了 %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s. I also gave him %s"] = "%s 为我的 %s 附魔了 %s，我也为其 %s 附魔了 %s。我还给了对方 %s",
        ["%s enchanted my %s with %s and gave me %s. I enchanted their %s with %s"] = "%s 为我的 %s 附魔了 %s，并给了我 %s。我为其 %s 附魔了 %s",
        ["%s from %s"] = "%s，来自 %s",
        ["from %s"] = "来自 %s",
        ["I received %s"] = "我收到了 %s",
        ["I received %s from %s"] = "我收到了 %s，来自 %s",
        ["I received %sx%s"] = "我收到了 %sx%s", -- I gave [item]x3
        ["from %s and got my %s enchanted with %s"] = "来自 %s，并让我的 %s 附魔了 %s",
        ["%s from %s and got my %s enchanted with %s"] = "%s，来自 %s，并让我的 %s 附魔了 %s",

        --[[ AWARD ]]
        ["Random winner for %s selected (%s)"] = "已为 %s 随机选出获胜者 (%s)", -- First %s is item, second %s is player,
        [" (LC votes: %s)"] = " (议会票数：%s)",
        ["Gargul Master Loot: %s rolled %s on %s instead of passing"] = "Gargul 拾取分配：%s 对 %s Roll了 %s，而非放弃",
        ["Hi ${player}, your ${cut} cut has arrived! - Gargul"] = "嗨 ${player}，你的 ${cut} 分成已到账！- Gargul",
    },

    --[[ esES ]]
    esES = {
        ["Gargul Master Loot: %s goes to %s, picked at random out of %d players"] = "Gargul Maestro despojador: %s es para %s, elegido al azar entre %d jugadores",
        ["Gargul Master Loot: %s wasn't assigned in time, %s keeps it"] = "Gargul Maestro despojador: %s no se asignó a tiempo, %s se lo queda",
        ["Pass"] = "Pasar",
        ["I'm using Gargul to distribute loot. It makes rolling easier so be sure to try it out!"] = "Uso Gargul para repartir el botín. Facilita las tiradas, ¡pruébalo!",

        --[[ BAG CHECK ]]
        ["Missing %s: %s"] = "Falta %s: %s", -- First %s = item, second %s is a list of players
        ["No bag check answer from: %s"] = "Sin respuesta a la revisión de bolsas de: %s",

        --[[ VERSION CHECK ]]
        ["Gargul missing for:"] = "A Gargul le falta en:",
        ["Gargul outdated for:"] = "Gargul desactualizado en:",
        ["The following players were offline:"] = "Los siguientes jugadores estaban desconectados:",

        --[[ ITEM AWARDED ]]
        ["%s was awarded to %s. Congrats!"] = "%s se adjudicó a %s. ¡Enhorabuena!",
        ["%s was awarded to %s for %s points. Congrats!"] = "%s se adjudicó a %s por %s puntos. ¡Enhorabuena!",
        ["%s was awarded to %s for %s. Congrats!"] = "%s se adjudicó a %s por %s. ¡Enhorabuena!",
        [" %s now has +%s"] = " %s ahora tiene +%s",

        --[[ TRADE DETAILS ]]
        ["I gave %s to %s"] = "Di %s a %s",
        ["I deleted a gold trade in which I gave %s to %s"] = "Eliminé un intercambio de oro en el que di %s a %s",
        ["I restored a gold trade in which I gave %s to %s"] = "Restauré un intercambio de oro en el que di %s a %s",
        ["I received %s from %s"] = "Recibí %s de %s",
        ["I deleted a gold trade in which I received %s from %s"] = "Eliminé un intercambio de oro en el que recibí %s de %s",
        ["I restored a gold trade in which I received %s from %s"] = "Restauré un intercambio de oro en el que recibí %s de %s",

        --[[ TRADE TIME ]]
        ["I have the following items left to trade"] = "Me quedan estos objetos por intercambiar",
        ["%s [BoE]"] = "%s [BoE]",

        --[[ BOOSTED ROLLS ]]
        ["Your %s roll is /rnd %d-%d%s"] = "Tu tirada de %s es /rnd %d-%d%s",
        ["Player %s's %s roll is /rnd %d-%d%s"] = "La tirada de %s de %s es /rnd %d-%d%s",
        ["(default)"] = "(por defecto)",

        --[[ PLUS ONES ]]
        ["+"] = "+",
        ["Your +1 total is %d"] = "Tu total de +1 es %d",
        ["Player %s's +1 total is %d"] = "El total de +1 de %s es %d",

        --[[ GDKP ]]
        ["I owe you %s. Enjoy!"] = "Te debo %s. ¡Que lo disfrutes!",
        ["You owe me %s. Thank you!"] = "Me debes %s. ¡Gracias!",
        ["Pot was updated, it now holds %s"] = "Bote actualizado, ahora tiene %s",
        ["Pot was updated after deleting an auction, it now holds %s"] = "Bote actualizado tras eliminar una subasta, ahora tiene %s",
        ["Pot was updated after restoring an auction, it now holds %s"] = "Bote actualizado tras restaurar una subasta, ahora tiene %s",
        ["I removed %s awarded to %s for %s"] = "Quité %s adjudicado a %s por %s",
        ["I restored %s awarded to %s for %s"] = "Restauré %s adjudicado a %s por %s",
        ["I removed %s from the pot"] = "Saqué %s del bote",
        ["I added %s back to the pot"] = "Devolví %s al bote",
        ["The pot now holds %s"] = "El bote tiene ahora %s",
        ["%s is the highest bidder - %s"] = "%s es el mejor postor - %s",
        ["Final Call on %s: %s seconds left to bid!"] = "Última llamada para %s: ¡quedan %s segundos para pujar!",
        ["Bid denied, the minimum bid is %s"] = "Puja denegada, la puja mínima es %s",
        ["Bid on %s. Minimum is %s - increment is %s. Use raid chat!"] = "Puja por %s. Mínimo: %s - incremento: %s. ¡Usa el chat de banda!",
        ["Stop your bids!"] = "¡Detened las pujas!",
        ["%s seconds to bid"] = "%s segundos para pujar",
        ["Total Pot: %s"] = "Bote total: %s",
        ["Base cut: %s"] = "Parte base: %s",

        --[[ MULTIAUCTION ]]
        ["I started a bidding session. Can't see it? Make sure to download/update Gargul!"] = "Empecé una sesión de pujas. ¿No la ves? ¡Descarga o actualiza Gargul!",
        ["I resumed a previous bidding session, double check your bids!"] = "Reanudé una sesión de pujas anterior, ¡revisa tus pujas!",
        ["I added %s item(s) to the auction for a total of %s"] = "Añadí %s objeto(s) a la subasta por un total de %s",
        ["Multi-auction finished. The pot now holds %s"] = "Subasta múltiple finalizada. El bote tiene ahora %s",

        --[[ SOFTRES ]]
        ["You reserved %s"] = "Reservaste %s", -- %s is a summary of all items or the ["%s (%sx)"] format (if more than 1 reserve)
        ["%s (%sx)"] = "%s (%sx)", -- First %s = item, second %s is times reserved if higher than 1
        ["It seems like you didn't soft-reserve anything yet, check the soft-res sheet or ask your loot master"] = "Parece que aún no has reservado nada; consulta la hoja de reservas o pregunta a tu jefe de botín",
        ["%s (This item is hard-reserved!)"] = "%s (¡Este objeto está reservado de forma estricta!)",
        ["Reserved by: %s"] = "Reservado por: %s",
        ["Missing soft-reserves from: %s"] = "Faltan reservas de: %s",
        ["You only reserved %s of %s items, add the rest on softres.it"] = "Solo reservaste %s de %s objetos, añade el resto en softres.it",
        ["I just imported soft-reserves into Gargul. Whisper !sr to double-check your reserves!"] = "Acabo de importar las reservas en Gargul. ¡Susurra !sr para revisar las tuyas!",

        --[[ THATSMYBIS ]]
        ["TMB Wishlist: %s"] = "Lista de deseos de TMB: %s",
        ["%s Priority: %s"] = "%s Prioridad: %s", -- First %s can be TMB/DFT/CPR

        --[[ PACKMULE ]]
        ["%s was set as disenchanter"] = "%s fue designado como desencantador",
        ["%s will be disenchanted by %s"] = "%s será desencantado por %s",

        --[[ ROLLING ]]
        ["You have %s seconds to roll on %s"] = "Tienes %s segundos para tirar por %s",
        ["Stop your rolls!"] = "¡Detened las tiradas!",
        ["%s seconds to roll"] = "%s segundos para tirar",
        ["This item was reserved by: %s"] = "Este objeto fue reservado por: %s",
        ["These players have the highest %s prio: %s"] = "Estos jugadores tienen la mayor prioridad de %s: %s", -- First %s can be TMB/DFT/CPR

        --[[ TradeWindow / Trade ]]
        ["I tried to trade you, but was unsuccessful - trade me for ${item} asap!"] = "Intenté comerciar contigo sin éxito: ¡comercia conmigo por ${item} cuanto antes!",
        ["%s to %s"] = "%s a %s",
        ["to %s"] = "a %s",
        ["I gave %s"] = "Di %s",
        ["I gave %s to %s"] = "Di %s a %s",
        ["I gave %sx%s"] = "Di %sx%s", -- I gave [item]x3
        ["I enchanted %s with %s for %s"] = "Encanté %s con %s por %s",
        ["I enchanted %s with %s for %s and gave %s"] = "Encanté %s con %s por %s y di %s",
        ["I enchanted %s with %s for %s and received %s"] = "Encanté %s con %s por %s y recibí %s",
        ["to %s and enchanted their %s with %s"] = "a %s y encanté su %s con %s",
        ["%s to %s and enchanted their %s with %s"] = "%s a %s y encanté su %s con %s",
        ["%s enchanted my %s with %s"] = "%s encantó mi %s con %s",
        ["%s enchanted my %s with %s and gave me %s"] = "%s encantó mi %s con %s y me dio %s",
        ["%s enchanted my %s with %s for %s"] = "%s encantó mi %s con %s por %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s"] = "%s encantó mi %s con %s y yo encanté su %s con %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s. I also gave him %s"] = "%s encantó mi %s con %s y yo encanté su %s con %s. También le di %s",
        ["%s enchanted my %s with %s and gave me %s. I enchanted their %s with %s"] = "%s encantó mi %s con %s y me dio %s. Yo encanté su %s con %s",
        ["%s from %s"] = "%s de %s",
        ["from %s"] = "de %s",
        ["I received %s"] = "Recibí %s",
        ["I received %s from %s"] = "Recibí %s de %s",
        ["I received %sx%s"] = "Recibí %sx%s", -- I gave [item]x3
        ["from %s and got my %s enchanted with %s"] = "de %s y me encantó mi %s con %s",
        ["%s from %s and got my %s enchanted with %s"] = "%s de %s y me encantó mi %s con %s",

        --[[ AWARD ]]
        ["Random winner for %s selected (%s)"] = "Ganador aleatorio de %s elegido (%s)", -- First %s is item, second %s is player,
        [" (LC votes: %s)"] = " (votos del CB: %s)",
        ["Gargul Master Loot: %s rolled %s on %s instead of passing"] = "Gargul Maestro despojador: %s sacó %s en %s en lugar de pasar",
        ["Hi ${player}, your ${cut} cut has arrived! - Gargul"] = "Hola ${player}, ¡tu parte de ${cut} ha llegado! - Gargul",
    },

    --[[ frFR
        These translations where provided by
        - Bhahlou
    ]]
    frFR = {
        ["Gargul Master Loot: %s goes to %s, picked at random out of %d players"] = "Gargul Master Loot : %s va à %s, tiré au hasard parmi %d joueurs",
        ["Gargul Master Loot: %s wasn't assigned in time, %s keeps it"] = "Gargul Master Loot : %s n'a pas été attribué à temps, %s le garde",
        ["Pass"] = "Passer",
        ["I'm using Gargul to distribute loot. It makes rolling easier so be sure to try it out!"] = "J'utilise Gargul pour distribuer le butin. Ça facilite les rolls, essayez-le !",

        --[[ BAG CHECK ]]
        ["Missing %s: %s"] = "%s manquant pour : %s", -- First %s = item, second %s is a list of players
        ["No bag check answer from: %s"] = "Pas de réponse à la vérification des sacs de : %s",

        --[[ VERSION CHECK ]]
        ["Gargul missing for:"] = "Gargul manquant pour :",
        ["Gargul outdated for:"] = "Gargul obsolète pour :",
        ["The following players were offline:"] = "Ces joueurs étaient hors ligne :",

        --[[ ITEM AWARDED ]]
        ["%s was awarded to %s. Congrats!"] = "%s a été attribué à %s. Félicitations !",
        ["%s was awarded to %s for %s points. Congrats!"] = "%s a été attribué à %s pour %s points. Félicitations !",
        ["%s was awarded to %s for %s. Congrats!"] = "%s a été attribué à %s pour %s. Félicitations !",
        [" %s now has +%s"] = " %s a maintenant +%s",

        --[[ TRADE DETAILS ]]
        ["I gave %s to %s"] = "J'ai donné %s à %s",
        ["I deleted a gold trade in which I gave %s to %s"] = "J'ai supprimé un échange d'or où j'avais donné %s à %s",
        ["I restored a gold trade in which I gave %s to %s"] = "J'ai restauré un échange d'or où j'avais donné %s à %s",
        ["I received %s from %s"] = "J'ai reçu %s de %s",
        ["I deleted a gold trade in which I received %s from %s"] = "J'ai supprimé un échange d'or où j'avais reçu %s de %s",
        ["I restored a gold trade in which I received %s from %s"] = "J'ai restauré un échange d'or où j'avais reçu %s de %s",

        --[[ TRADE TIME ]]
        ["I have the following items left to trade"] = "Il me reste ces objets à échanger",
        ["%s [BoE]"] = "%s [LqE]",

        --[[ BOOSTED ROLLS ]]
        ["Your %s roll is /rnd %d-%d%s"] = "Ton roll %s est /rnd %d-%d%s",
        ["Player %s's %s roll is /rnd %d-%d%s"] = "Le roll %s de %s est /rnd %d-%d%s",
        ["(default)"] = "(par défaut)",

        --[[ PLUS ONES ]]
        ["+"] = "+",
        ["Your +1 total is %d"] = "Ton total de +1 est %d",
        ["Player %s's +1 total is %d"] = "Le total de +1 de %s est %d",

        --[[ GDKP ]]
        ["I owe you %s. Enjoy!"] = "Je te dois %s. Profite-en !",
        ["You owe me %s. Thank you!"] = "Tu me dois %s. Merci !",
        ["Pot was updated, it now holds %s"] = "Pot mis à jour, il contient maintenant %s",
        ["Pot was updated after deleting an auction, it now holds %s"] = "Pot mis à jour après suppression d'une enchère, il contient maintenant %s",
        ["Pot was updated after restoring an auction, it now holds %s"] = "Pot mis à jour après restauration d'une enchère, il contient maintenant %s",
        ["I removed %s awarded to %s for %s"] = "J'ai retiré %s attribué à %s pour %s",
        ["I restored %s awarded to %s for %s"] = "J'ai restauré %s attribué à %s pour %s",
        ["I removed %s from the pot"] = "J'ai retiré %s du pot",
        ["I added %s back to the pot"] = "J'ai remis %s dans le pot",
        ["The pot now holds %s"] = "Le pot contient maintenant %s",
        ["%s is the highest bidder - %s"] = "%s est le meilleur enchérisseur - %s",
        ["Final Call on %s: %s seconds left to bid!"] = "Dernier appel sur %s : %s secondes pour enchérir !",
        ["Bid denied, the minimum bid is %s"] = "Enchère refusée, l'enchère minimale est de %s",
        ["Bid on %s. Minimum is %s - increment is %s. Use raid chat!"] = "Enchères sur %s. Minimum : %s - palier : %s. Utilisez le chat de raid !",
        ["Stop your bids!"] = "Arrêtez vos enchères !",
        ["%s seconds to bid"] = "%s secondes pour enchérir",
        ["Total Pot: %s"] = "Pot total : %s",
        ["Base cut: %s"] = "Part de base : %s",

        --[[ MULTIAUCTION ]]
        ["I started a bidding session. Can't see it? Make sure to download/update Gargul!"] = "J'ai lancé une session d'enchères. Vous ne la voyez pas ? Installez ou mettez à jour Gargul !",
        ["I resumed a previous bidding session, double check your bids!"] = "J'ai repris une session d'enchères précédente, vérifiez vos enchères !",
        ["I added %s item(s) to the auction for a total of %s"] = "J'ai ajouté %s objet(s) à l'enchère pour un total de %s",
        ["Multi-auction finished. The pot now holds %s"] = "Enchères multiples terminées. Le pot contient maintenant %s",

        --[[ SOFTRES ]]
        ["You reserved %s"] = "Tu as réservé %s", -- %s is a summary of all items or the ["%s (%sx)"] format (if more than 1 reserve)
        ["%s (%sx)"] = "%s (%sx)", -- First %s = item, second %s is times reserved if higher than 1
        ["It seems like you didn't soft-reserve anything yet, check the soft-res sheet or ask your loot master"] = "Il semble que tu n'aies encore rien soft-reserve, consulte la feuille soft-res ou demande à ton maître du butin",
        ["%s (This item is hard-reserved!)"] = "%s (Cet objet est hard-reserve !)",
        ["Reserved by: %s"] = "Réservé par : %s",
        ["Missing soft-reserves from: %s"] = "Soft-reserves manquantes pour : %s",
        ["You only reserved %s of %s items, add the rest on softres.it"] = "Tu n'as réservé que %s objets sur %s, ajoute le reste sur softres.it",
        ["I just imported soft-reserves into Gargul. Whisper !sr to double-check your reserves!"] = "Je viens d'importer les soft-reserves dans Gargul. Chuchotez !sr pour vérifier vos réservations !",

        --[[ THATSMYBIS ]]
        ["TMB Wishlist: %s"] = "Wishlist TMB : %s",
        ["%s Priority: %s"] = "Priorité %s : %s", -- First %s can be TMB/DFT/CPR

        --[[ PACKMULE ]]
        ["%s was set as disenchanter"] = "%s est désormais le désenchanteur",
        ["%s will be disenchanted by %s"] = "%s sera désenchanté par %s",

        --[[ ROLLING ]]
        ["You have %s seconds to roll on %s"] = "Tu as %s secondes pour roll sur %s",
        ["Stop your rolls!"] = "Arrêtez vos rolls !",
        ["%s seconds to roll"] = "%s secondes pour roll",
        ["This item was reserved by: %s"] = "Cet objet a été réservé par : %s",
        ["These players have the highest %s prio: %s"] = "Ces joueurs ont la plus haute prio %s : %s", -- First %s can be TMB/DFT/CPR

        --[[ TradeWindow / Trade ]]
        ["I tried to trade you, but was unsuccessful - trade me for ${item} asap!"] = "J'ai essayé de t'échanger, sans succès - échange avec moi pour ${item} dès que possible !",
        ["%s to %s"] = "%s à %s",
        ["to %s"] = "à %s",
        ["I gave %s"] = "J'ai donné %s",
        ["I gave %s to %s"] = "J'ai donné %s à %s",
        ["I gave %sx%s"] = "J'ai donné %sx%s", -- I gave [item]x3
        ["I enchanted %s with %s for %s"] = "J'ai enchanté %s avec %s pour %s",
        ["I enchanted %s with %s for %s and gave %s"] = "J'ai enchanté %s avec %s pour %s et j'ai donné %s",
        ["I enchanted %s with %s for %s and received %s"] = "J'ai enchanté %s avec %s pour %s et j'ai reçu %s",
        ["to %s and enchanted their %s with %s"] = "à %s et j'ai enchanté son %s avec %s",
        ["%s to %s and enchanted their %s with %s"] = "%s à %s et j'ai enchanté son %s avec %s",
        ["%s enchanted my %s with %s"] = "%s a enchanté mon %s avec %s",
        ["%s enchanted my %s with %s and gave me %s"] = "%s a enchanté mon %s avec %s et m'a donné %s",
        ["%s enchanted my %s with %s for %s"] = "%s a enchanté mon %s avec %s pour %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s"] = "%s a enchanté mon %s avec %s et j'ai enchanté son %s avec %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s. I also gave him %s"] = "%s a enchanté mon %s avec %s et j'ai enchanté son %s avec %s. Je lui ai aussi donné %s",
        ["%s enchanted my %s with %s and gave me %s. I enchanted their %s with %s"] = "%s a enchanté mon %s avec %s et m'a donné %s. J'ai enchanté son %s avec %s",
        ["%s from %s"] = "%s de %s",
        ["from %s"] = "de %s",
        ["I received %s"] = "J'ai reçu %s",
        ["I received %s from %s"] = "J'ai reçu %s de %s",
        ["I received %sx%s"] = "J'ai reçu %sx%s", -- I gave [item]x3
        ["from %s and got my %s enchanted with %s"] = "de %s et mon %s a été enchanté avec %s",
        ["%s from %s and got my %s enchanted with %s"] = "%s de %s et mon %s a été enchanté avec %s",

        --[[ AWARD ]]
        ["Random winner for %s selected (%s)"] = "Gagnant tiré au sort pour %s (%s)", -- First %s is item, second %s is player,
        [" (LC votes: %s)"] = " (votes du conseil : %s)",
        ["Gargul Master Loot: %s rolled %s on %s instead of passing"] = "Gargul Master Loot : %s a roll %s sur %s au lieu de passer",
        ["Hi ${player}, your ${cut} cut has arrived! - Gargul"] = "Salut ${player}, ta part de ${cut} est arrivée ! - Gargul",
    },

    --[[ itIT ]]
    itIT = {
        ["Gargul Master Loot: %s goes to %s, picked at random out of %d players"] = "Gargul Master Loot: %s va a %s, scelto a caso tra %d giocatori",
        ["Gargul Master Loot: %s wasn't assigned in time, %s keeps it"] = "Gargul Master Loot: %s non è stato assegnato in tempo, lo tiene %s",
        ["Pass"] = "Passo",
        ["I'm using Gargul to distribute loot. It makes rolling easier so be sure to try it out!"] = "Uso Gargul per distribuire il bottino. Rende i tiri più semplici, provalo!",

        --[[ BAG CHECK ]]
        ["Missing %s: %s"] = "%s mancante per: %s", -- First %s = item, second %s is a list of players
        ["No bag check answer from: %s"] = "Nessuna risposta al controllo borse da: %s",

        --[[ VERSION CHECK ]]
        ["Gargul missing for:"] = "Gargul mancante per:",
        ["Gargul outdated for:"] = "Gargul non aggiornato per:",
        ["The following players were offline:"] = "I seguenti giocatori erano offline:",

        --[[ ITEM AWARDED ]]
        ["%s was awarded to %s. Congrats!"] = "%s è stato assegnato a %s. Complimenti!",
        ["%s was awarded to %s for %s points. Congrats!"] = "%s è stato assegnato a %s per %s punti. Complimenti!",
        ["%s was awarded to %s for %s. Congrats!"] = "%s è stato assegnato a %s per %s. Complimenti!",
        [" %s now has +%s"] = " %s ora ha +%s",

        --[[ TRADE DETAILS ]]
        ["I gave %s to %s"] = "Ho dato %s a %s",
        ["I deleted a gold trade in which I gave %s to %s"] = "Ho eliminato uno scambio di oro in cui avevo dato %s a %s",
        ["I restored a gold trade in which I gave %s to %s"] = "Ho ripristinato uno scambio di oro in cui avevo dato %s a %s",
        ["I received %s from %s"] = "Ho ricevuto %s da %s",
        ["I deleted a gold trade in which I received %s from %s"] = "Ho eliminato uno scambio di oro in cui avevo ricevuto %s da %s",
        ["I restored a gold trade in which I received %s from %s"] = "Ho ripristinato uno scambio di oro in cui avevo ricevuto %s da %s",

        --[[ TRADE TIME ]]
        ["I have the following items left to trade"] = "Mi restano da scambiare i seguenti oggetti",
        ["%s [BoE]"] = "%s [BoE]",

        --[[ BOOSTED ROLLS ]]
        ["Your %s roll is /rnd %d-%d%s"] = "Il tuo tiro %s è /rnd %d-%d%s",
        ["Player %s's %s roll is /rnd %d-%d%s"] = "Il tiro %s di %s è /rnd %d-%d%s",
        ["(default)"] = "(predefinito)",

        --[[ PLUS ONES ]]
        ["+"] = "+",
        ["Your +1 total is %d"] = "Il tuo totale +1 è %d",
        ["Player %s's +1 total is %d"] = "Il totale +1 di %s è %d",

        --[[ GDKP ]]
        ["I owe you %s. Enjoy!"] = "Ti devo %s. Buon divertimento!",
        ["You owe me %s. Thank you!"] = "Mi devi %s. Grazie!",
        ["Pot was updated, it now holds %s"] = "Piatto aggiornato, ora contiene %s",
        ["Pot was updated after deleting an auction, it now holds %s"] = "Piatto aggiornato dopo l'eliminazione di un'asta, ora contiene %s",
        ["Pot was updated after restoring an auction, it now holds %s"] = "Piatto aggiornato dopo il ripristino di un'asta, ora contiene %s",
        ["I removed %s awarded to %s for %s"] = "Ho rimosso %s assegnato a %s per %s",
        ["I restored %s awarded to %s for %s"] = "Ho ripristinato %s assegnato a %s per %s",
        ["I removed %s from the pot"] = "Ho tolto %s dal piatto",
        ["I added %s back to the pot"] = "Ho rimesso %s nel piatto",
        ["The pot now holds %s"] = "Il piatto ora contiene %s",
        ["%s is the highest bidder - %s"] = "%s è il miglior offerente - %s",
        ["Final Call on %s: %s seconds left to bid!"] = "Ultima chiamata per %s: restano %s secondi per offrire!",
        ["Bid denied, the minimum bid is %s"] = "Offerta rifiutata, l'offerta minima è %s",
        ["Bid on %s. Minimum is %s - increment is %s. Use raid chat!"] = "Offerte su %s. Minimo: %s - rilancio: %s. Usa la chat di raid!",
        ["Stop your bids!"] = "Fermate le offerte!",
        ["%s seconds to bid"] = "%s secondi per offrire",
        ["Total Pot: %s"] = "Piatto totale: %s",
        ["Base cut: %s"] = "Quota base: %s",

        --[[ MULTIAUCTION ]]
        ["I started a bidding session. Can't see it? Make sure to download/update Gargul!"] = "Ho avviato una sessione di offerte. Non la vedi? Scarica/aggiorna Gargul!",
        ["I resumed a previous bidding session, double check your bids!"] = "Ho ripreso una sessione di offerte precedente, ricontrolla le tue offerte!",
        ["I added %s item(s) to the auction for a total of %s"] = "Ho aggiunto %s oggetto/i all'asta per un totale di %s",
        ["Multi-auction finished. The pot now holds %s"] = "Multiasta terminata. Il piatto ora contiene %s",

        --[[ SOFTRES ]]
        ["You reserved %s"] = "Hai riservato %s", -- %s is a summary of all items or the ["%s (%sx)"] format (if more than 1 reserve)
        ["%s (%sx)"] = "%s (%sx)", -- First %s = item, second %s is times reserved if higher than 1
        ["It seems like you didn't soft-reserve anything yet, check the soft-res sheet or ask your loot master"] = "Sembra che tu non abbia ancora fatto nessuna soft reserve: controlla il foglio delle SR o chiedi al loot master",
        ["%s (This item is hard-reserved!)"] = "%s (Questo oggetto è riservato in modo esclusivo!)",
        ["Reserved by: %s"] = "Riservato da: %s",
        ["Missing soft-reserves from: %s"] = "Soft reserve mancanti da: %s",
        ["You only reserved %s of %s items, add the rest on softres.it"] = "Hai riservato solo %s oggetti su %s, aggiungi il resto su softres.it",
        ["I just imported soft-reserves into Gargul. Whisper !sr to double-check your reserves!"] = "Ho appena importato le soft reserve in Gargul. Sussurrami !sr per ricontrollare le tue riserve!",

        --[[ THATSMYBIS ]]
        ["TMB Wishlist: %s"] = "Wishlist TMB: %s",
        ["%s Priority: %s"] = "Priorità %s: %s", -- First %s can be TMB/DFT/CPR

        --[[ PACKMULE ]]
        ["%s was set as disenchanter"] = "%s è stato impostato come disincantatore",
        ["%s will be disenchanted by %s"] = "%s verrà disincantato da %s",

        --[[ ROLLING ]]
        ["You have %s seconds to roll on %s"] = "Hai %s secondi per tirare su %s",
        ["Stop your rolls!"] = "Fermate i tiri!",
        ["%s seconds to roll"] = "%s secondi per tirare",
        ["This item was reserved by: %s"] = "Questo oggetto è stato riservato da: %s",
        ["These players have the highest %s prio: %s"] = "Questi giocatori hanno la priorità %s più alta: %s", -- First %s can be TMB/DFT/CPR

        --[[ TradeWindow / Trade ]]
        ["I tried to trade you, but was unsuccessful - trade me for ${item} asap!"] = "Ho provato a scambiare con te ma non ci sono riuscito - scambia con me per ${item} appena puoi!",
        ["%s to %s"] = "%s a %s",
        ["to %s"] = "a %s",
        ["I gave %s"] = "Ho dato %s",
        ["I gave %s to %s"] = "Ho dato %s a %s",
        ["I gave %sx%s"] = "Ho dato %sx%s", -- I gave [item]x3
        ["I enchanted %s with %s for %s"] = "Ho incantato %s con %s per %s",
        ["I enchanted %s with %s for %s and gave %s"] = "Ho incantato %s con %s per %s e ho dato %s",
        ["I enchanted %s with %s for %s and received %s"] = "Ho incantato %s con %s per %s e ho ricevuto %s",
        ["to %s and enchanted their %s with %s"] = "a %s e ho incantato il suo %s con %s",
        ["%s to %s and enchanted their %s with %s"] = "%s a %s e ho incantato il suo %s con %s",
        ["%s enchanted my %s with %s"] = "%s ha incantato il mio %s con %s",
        ["%s enchanted my %s with %s and gave me %s"] = "%s ha incantato il mio %s con %s e mi ha dato %s",
        ["%s enchanted my %s with %s for %s"] = "%s ha incantato il mio %s con %s per %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s"] = "%s ha incantato il mio %s con %s e io ho incantato il suo %s con %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s. I also gave him %s"] = "%s ha incantato il mio %s con %s e io ho incantato il suo %s con %s. Gli ho dato anche %s",
        ["%s enchanted my %s with %s and gave me %s. I enchanted their %s with %s"] = "%s ha incantato il mio %s con %s e mi ha dato %s. Io ho incantato il suo %s con %s",
        ["%s from %s"] = "%s da %s",
        ["from %s"] = "da %s",
        ["I received %s"] = "Ho ricevuto %s",
        ["I received %s from %s"] = "Ho ricevuto %s da %s",
        ["I received %sx%s"] = "Ho ricevuto %sx%s", -- I gave [item]x3
        ["from %s and got my %s enchanted with %s"] = "da %s e ho fatto incantare il mio %s con %s",
        ["%s from %s and got my %s enchanted with %s"] = "%s da %s e ho fatto incantare il mio %s con %s",

        --[[ AWARD ]]
        ["Random winner for %s selected (%s)"] = "Vincitore casuale per %s estratto (%s)", -- First %s is item, second %s is player,
        [" (LC votes: %s)"] = " (voti CdB: %s)",
        ["Gargul Master Loot: %s rolled %s on %s instead of passing"] = "Gargul Master Loot: %s ha tirato %s su %s invece di passare",
        ["Hi ${player}, your ${cut} cut has arrived! - Gargul"] = "Ciao ${player}, la tua quota di ${cut} è arrivata! - Gargul",
    },

    --[[ koKR ]]
    koKR = {
        ["Gargul Master Loot: %s goes to %s, picked at random out of %d players"] = "Gargul 전리품 담당자: %s → %s님 (%d명 중 무작위 선택)",
        ["Gargul Master Loot: %s wasn't assigned in time, %s keeps it"] = "Gargul 전리품 담당자: %s 아이템이 시간 안에 배정되지 않아 %s님이 갖습니다",
        ["Pass"] = "포기",
        ["I'm using Gargul to distribute loot. It makes rolling easier so be sure to try it out!"] = "Gargul로 전리품을 분배하고 있습니다. 주사위 진행이 쉬워지니 꼭 써 보세요!",

        --[[ BAG CHECK ]]
        ["Missing %s: %s"] = "%s 부족: %s", -- First %s = item, second %s is a list of players
        ["No bag check answer from: %s"] = "가방 확인 응답 없음: %s",

        --[[ VERSION CHECK ]]
        ["Gargul missing for:"] = "Gargul이 없는 사람:",
        ["Gargul outdated for:"] = "Gargul 버전이 오래된 사람:",
        ["The following players were offline:"] = "다음 플레이어는 오프라인이었습니다:",

        --[[ ITEM AWARDED ]]
        ["%s was awarded to %s. Congrats!"] = "%s을(를) %s님에게 분배했습니다. 축하합니다!",
        ["%s was awarded to %s for %s points. Congrats!"] = "%s을(를) %s님에게 %s포인트에 분배했습니다. 축하합니다!",
        ["%s was awarded to %s for %s. Congrats!"] = "%s을(를) %s님에게 %s에 분배했습니다. 축하합니다!",
        [" %s now has +%s"] = " %s님은 이제 +%s입니다",

        --[[ TRADE DETAILS ]]
        ["I gave %s to %s"] = "%s을(를) %s님에게 줬습니다",
        ["I deleted a gold trade in which I gave %s to %s"] = "%s을(를) %s님에게 준 골드 거래를 삭제했습니다",
        ["I restored a gold trade in which I gave %s to %s"] = "%s을(를) %s님에게 준 골드 거래를 복원했습니다",
        ["I received %s from %s"] = "%s님에게서 %s을(를) 받았습니다",
        ["I deleted a gold trade in which I received %s from %s"] = "%s님에게서 %s을(를) 받은 골드 거래를 삭제했습니다",
        ["I restored a gold trade in which I received %s from %s"] = "%s님에게서 %s을(를) 받은 골드 거래를 복원했습니다",

        --[[ TRADE TIME ]]
        ["I have the following items left to trade"] = "거래할 아이템이 아직 남아 있습니다",
        ["%s [BoE]"] = "%s [착귀]",

        --[[ BOOSTED ROLLS ]]
        ["Your %s roll is /rnd %d-%d%s"] = "내 %s 주사위는 /rnd %d-%d%s입니다",
        ["Player %s's %s roll is /rnd %d-%d%s"] = "%s님의 %s 주사위는 /rnd %d-%d%s입니다",
        ["(default)"] = "(기본)",

        --[[ PLUS ONES ]]
        ["+"] = "+",
        ["Your +1 total is %d"] = "내 +1 합계는 %d입니다",
        ["Player %s's +1 total is %d"] = "%s님의 +1 합계는 %d입니다",

        --[[ GDKP ]]
        ["I owe you %s. Enjoy!"] = "%s을(를) 드려야 합니다. 즐기세요!",
        ["You owe me %s. Thank you!"] = "저에게 %s을(를) 주셔야 합니다. 감사합니다!",
        ["Pot was updated, it now holds %s"] = "판돈이 갱신되었습니다. 현재 %s입니다",
        ["Pot was updated after deleting an auction, it now holds %s"] = "경매 삭제 후 판돈이 갱신되었습니다. 현재 %s입니다",
        ["Pot was updated after restoring an auction, it now holds %s"] = "경매 복원 후 판돈이 갱신되었습니다. 현재 %s입니다",
        ["I removed %s awarded to %s for %s"] = "%s님에게 %s에 분배했던 %s을(를) 제거했습니다",
        ["I restored %s awarded to %s for %s"] = "%s님에게 %s에 분배했던 %s을(를) 복원했습니다",
        ["I removed %s from the pot"] = "판돈에서 %s을(를) 제거했습니다",
        ["I added %s back to the pot"] = "%s을(를) 판돈에 다시 추가했습니다",
        ["The pot now holds %s"] = "현재 판돈은 %s입니다",
        ["%s is the highest bidder - %s"] = "%s님이 최고 입찰자입니다 - %s",
        ["Final Call on %s: %s seconds left to bid!"] = "%s 마지막 알림: 입찰까지 %s초 남았습니다!",
        ["Bid denied, the minimum bid is %s"] = "입찰이 거부되었습니다. 최소 입찰가는 %s입니다",
        ["Bid on %s. Minimum is %s - increment is %s. Use raid chat!"] = "%s 입찰하세요. 최소 %s, 입찰 단위 %s. 공격대 채팅을 사용하세요!",
        ["Stop your bids!"] = "입찰을 멈추세요!",
        ["%s seconds to bid"] = "입찰 시간 %s초",
        ["Total Pot: %s"] = "총 판돈: %s",
        ["Base cut: %s"] = "기본 몫: %s",

        --[[ MULTIAUCTION ]]
        ["I started a bidding session. Can't see it? Make sure to download/update Gargul!"] = "입찰 세션을 시작했습니다. 보이지 않나요? Gargul을 다운로드/업데이트하세요!",
        ["I resumed a previous bidding session, double check your bids!"] = "이전 입찰 세션을 재개했습니다. 입찰을 다시 확인하세요!",
        ["I added %s item(s) to the auction for a total of %s"] = "경매에 아이템 %s개를 추가했습니다 (총 %s)",
        ["Multi-auction finished. The pot now holds %s"] = "다중 경매가 끝났습니다. 현재 판돈은 %s입니다",

        --[[ SOFTRES ]]
        ["You reserved %s"] = "%s을(를) 리저브했습니다", -- %s is a summary of all items or the ["%s (%sx)"] format (if more than 1 reserve)
        ["%s (%sx)"] = "%s (%sx)", -- First %s = item, second %s is times reserved if higher than 1
        ["It seems like you didn't soft-reserve anything yet, check the soft-res sheet or ask your loot master"] = "아직 소프트 리저브를 하지 않은 것 같습니다. softres 시트를 확인하거나 전리품 담당자에게 문의하세요",
        ["%s (This item is hard-reserved!)"] = "%s (이 아이템은 하드 리저브되었습니다!)",
        ["Reserved by: %s"] = "리저브한 사람: %s",
        ["Missing soft-reserves from: %s"] = "소프트 리저브가 없는 사람: %s",
        ["You only reserved %s of %s items, add the rest on softres.it"] = "%s/%s개만 리저브했습니다. 나머지는 softres.it에서 추가하세요",
        ["I just imported soft-reserves into Gargul. Whisper !sr to double-check your reserves!"] = "방금 Gargul에 소프트 리저브를 가져왔습니다. !sr 귓속말로 내 리저브를 확인하세요!",

        --[[ THATSMYBIS ]]
        ["TMB Wishlist: %s"] = "TMB 위시리스트: %s",
        ["%s Priority: %s"] = "%s 우선순위: %s", -- First %s can be TMB/DFT/CPR

        --[[ PACKMULE ]]
        ["%s was set as disenchanter"] = "%s님을 마력 추출자로 설정했습니다",
        ["%s will be disenchanted by %s"] = "%s은(는) %s님이 마력 추출합니다",

        --[[ ROLLING ]]
        ["You have %s seconds to roll on %s"] = "%s 주사위를 굴릴 시간은 %s초입니다",
        ["Stop your rolls!"] = "주사위를 멈추세요!",
        ["%s seconds to roll"] = "주사위 시간 %s초",
        ["This item was reserved by: %s"] = "이 아이템을 리저브한 사람: %s",
        ["These players have the highest %s prio: %s"] = "%s 우선순위가 가장 높은 플레이어: %s", -- First %s can be TMB/DFT/CPR

        --[[ TradeWindow / Trade ]]
        ["I tried to trade you, but was unsuccessful - trade me for ${item} asap!"] = "거래를 시도했지만 실패했습니다 - ${item} 받으러 최대한 빨리 거래 걸어 주세요!",
        ["%s to %s"] = "%s → %s",
        ["to %s"] = "%s님에게",
        ["I gave %s"] = "%s을(를) 줬습니다",
        ["I gave %s to %s"] = "%s을(를) %s님에게 줬습니다",
        ["I gave %sx%s"] = "%sx%s을(를) 줬습니다", -- I gave [item]x3
        ["I enchanted %s with %s for %s"] = "%s에 %s 마법부여를 해줬습니다 (%s)",
        ["I enchanted %s with %s for %s and gave %s"] = "%s에 %s 마법부여를 해주고 %s도 줬습니다 (%s)",
        ["I enchanted %s with %s for %s and received %s"] = "%s에 %s 마법부여를 해주고 %s도 받았습니다 (%s)",
        ["to %s and enchanted their %s with %s"] = "%s님에게 줬고 상대의 %s에 %s 마법부여를 해줬습니다",
        ["%s to %s and enchanted their %s with %s"] = "%s → %s, 그리고 상대의 %s에 %s 마법부여를 해줬습니다",
        ["%s enchanted my %s with %s"] = "%s님이 내 %s에 %s 마법부여를 해줬습니다",
        ["%s enchanted my %s with %s and gave me %s"] = "%s님이 내 %s에 %s 마법부여를 해주고 %s도 줬습니다",
        ["%s enchanted my %s with %s for %s"] = "%s님이 내 %s에 %s 마법부여를 해줬습니다 (%s)",
        ["%s enchanted my %s with %s and I enchanted their %s with %s"] = "%s님이 내 %s에 %s 마법부여를 해줬고, 나도 상대의 %s에 %s 마법부여를 해줬습니다",
        ["%s enchanted my %s with %s and I enchanted their %s with %s. I also gave him %s"] = "%s님이 내 %s에 %s 마법부여를 해줬고, 나도 상대의 %s에 %s 마법부여를 해줬습니다. 그리고 %s도 줬습니다",
        ["%s enchanted my %s with %s and gave me %s. I enchanted their %s with %s"] = "%s님이 내 %s에 %s 마법부여를 해주고 %s도 줬습니다. 나도 상대의 %s에 %s 마법부여를 해줬습니다",
        ["%s from %s"] = "%s (%s님에게서)",
        ["from %s"] = "%s님에게서",
        ["I received %s"] = "%s을(를) 받았습니다",
        ["I received %s from %s"] = "%s님에게서 %s을(를) 받았습니다",
        ["I received %sx%s"] = "%sx%s을(를) 받았습니다", -- I gave [item]x3
        ["from %s and got my %s enchanted with %s"] = "%s님에게서 받고 내 %s에 %s 마법부여를 받았습니다",
        ["%s from %s and got my %s enchanted with %s"] = "%s님에게서 %s을(를) 받고 내 %s에 %s 마법부여를 받았습니다",

        --[[ AWARD ]]
        ["Random winner for %s selected (%s)"] = "%s의 무작위 당첨자가 선택되었습니다 (%s)", -- First %s is item, second %s is player,
        [" (LC votes: %s)"] = " (위원회 투표: %s)",
        ["Gargul Master Loot: %s rolled %s on %s instead of passing"] = "Gargul 전리품 담당자: %s님이 포기하지 않고 %s 주사위를 굴렸습니다: %s",
        ["Hi ${player}, your ${cut} cut has arrived! - Gargul"] = "${player}님, ${cut} 몫이 도착했습니다! - Gargul",
    },

    --[[ ptBR ]]
    ptBR = {
        ["Gargul Master Loot: %s goes to %s, picked at random out of %d players"] = "Gargul Master Loot: %s vai para %s, sorteado entre %d jogadores",
        ["Gargul Master Loot: %s wasn't assigned in time, %s keeps it"] = "Gargul Master Loot: %s não foi atribuído a tempo, %s fica com ele",
        ["Pass"] = "Passar",
        ["I'm using Gargul to distribute loot. It makes rolling easier so be sure to try it out!"] = "Estou usando o Gargul para distribuir o saque. Ele facilita as rolagens, vale experimentar!",

        --[[ BAG CHECK ]]
        ["Missing %s: %s"] = "Falta %s: %s", -- First %s = item, second %s is a list of players
        ["No bag check answer from: %s"] = "Sem resposta à verificação de bolsas de: %s",

        --[[ VERSION CHECK ]]
        ["Gargul missing for:"] = "Sem Gargul:",
        ["Gargul outdated for:"] = "Gargul desatualizado:",
        ["The following players were offline:"] = "Estes jogadores estavam offline:",

        --[[ ITEM AWARDED ]]
        ["%s was awarded to %s. Congrats!"] = "%s foi entregue a %s. Parabéns!",
        ["%s was awarded to %s for %s points. Congrats!"] = "%s foi entregue a %s por %s pontos. Parabéns!",
        ["%s was awarded to %s for %s. Congrats!"] = "%s foi entregue a %s por %s. Parabéns!",
        [" %s now has +%s"] = " %s agora tem +%s",

        --[[ TRADE DETAILS ]]
        ["I gave %s to %s"] = "Dei %s para %s",
        ["I deleted a gold trade in which I gave %s to %s"] = "Excluí uma troca de ouro em que dei %s para %s",
        ["I restored a gold trade in which I gave %s to %s"] = "Restaurei uma troca de ouro em que dei %s para %s",
        ["I received %s from %s"] = "Recebi %s de %s",
        ["I deleted a gold trade in which I received %s from %s"] = "Excluí uma troca de ouro em que recebi %s de %s",
        ["I restored a gold trade in which I received %s from %s"] = "Restaurei uma troca de ouro em que recebi %s de %s",

        --[[ TRADE TIME ]]
        ["I have the following items left to trade"] = "Ainda tenho estes itens para trocar",
        ["%s [BoE]"] = "%s [BoE]",

        --[[ BOOSTED ROLLS ]]
        ["Your %s roll is /rnd %d-%d%s"] = "Sua rolagem %s é /rnd %d-%d%s",
        ["Player %s's %s roll is /rnd %d-%d%s"] = "A rolagem %s de %s é /rnd %d-%d%s",
        ["(default)"] = "(padrão)",

        --[[ PLUS ONES ]]
        ["+"] = "+",
        ["Your +1 total is %d"] = "Seu total de +1 é %d",
        ["Player %s's +1 total is %d"] = "O total de +1 de %s é %d",

        --[[ GDKP ]]
        ["I owe you %s. Enjoy!"] = "Devo %s a você. Aproveite!",
        ["You owe me %s. Thank you!"] = "Você me deve %s. Obrigado!",
        ["Pot was updated, it now holds %s"] = "Pote atualizado, agora tem %s",
        ["Pot was updated after deleting an auction, it now holds %s"] = "Pote atualizado após excluir um leilão, agora tem %s",
        ["Pot was updated after restoring an auction, it now holds %s"] = "Pote atualizado após restaurar um leilão, agora tem %s",
        ["I removed %s awarded to %s for %s"] = "Removi %s entregue a %s por %s",
        ["I restored %s awarded to %s for %s"] = "Restaurei %s entregue a %s por %s",
        ["I removed %s from the pot"] = "Removi %s do pote",
        ["I added %s back to the pot"] = "Devolvi %s ao pote",
        ["The pot now holds %s"] = "O pote agora tem %s",
        ["%s is the highest bidder - %s"] = "%s tem o maior lance - %s",
        ["Final Call on %s: %s seconds left to bid!"] = "Última chamada em %s: %s segundos para dar lance!",
        ["Bid denied, the minimum bid is %s"] = "Lance negado, o lance mínimo é %s",
        ["Bid on %s. Minimum is %s - increment is %s. Use raid chat!"] = "Lances em %s. Mínimo: %s - incremento: %s. Use o chat da raide!",
        ["Stop your bids!"] = "Parem os lances!",
        ["%s seconds to bid"] = "%s segundos para dar lance",
        ["Total Pot: %s"] = "Pote total: %s",
        ["Base cut: %s"] = "Parte base: %s",

        --[[ MULTIAUCTION ]]
        ["I started a bidding session. Can't see it? Make sure to download/update Gargul!"] = "Iniciei uma sessão de lances. Não está vendo? Baixe/atualize o Gargul!",
        ["I resumed a previous bidding session, double check your bids!"] = "Retomei uma sessão de lances anterior, confira seus lances!",
        ["I added %s item(s) to the auction for a total of %s"] = "Adicionei %s item(ns) ao leilão, totalizando %s",
        ["Multi-auction finished. The pot now holds %s"] = "Multileilão encerrado. O pote agora tem %s",

        --[[ SOFTRES ]]
        ["You reserved %s"] = "Você reservou %s", -- %s is a summary of all items or the ["%s (%sx)"] format (if more than 1 reserve)
        ["%s (%sx)"] = "%s (%sx)", -- First %s = item, second %s is times reserved if higher than 1
        ["It seems like you didn't soft-reserve anything yet, check the soft-res sheet or ask your loot master"] = "Parece que você ainda não fez nenhuma soft reserve. Confira a planilha de soft-res ou pergunte ao seu master looter",
        ["%s (This item is hard-reserved!)"] = "%s (Este item tem reserva rígida!)",
        ["Reserved by: %s"] = "Reservado por: %s",
        ["Missing soft-reserves from: %s"] = "Soft reserves faltando de: %s",
        ["You only reserved %s of %s items, add the rest on softres.it"] = "Você reservou apenas %s de %s itens, adicione o resto no softres.it",
        ["I just imported soft-reserves into Gargul. Whisper !sr to double-check your reserves!"] = "Acabei de importar as soft reserves no Gargul. Sussurre !sr para conferir suas reservas!",

        --[[ THATSMYBIS ]]
        ["TMB Wishlist: %s"] = "Lista de desejos do TMB: %s",
        ["%s Priority: %s"] = "%s Prioridade: %s", -- First %s can be TMB/DFT/CPR

        --[[ PACKMULE ]]
        ["%s was set as disenchanter"] = "%s foi definido como desencantador",
        ["%s will be disenchanted by %s"] = "%s será desencantado por %s",

        --[[ ROLLING ]]
        ["You have %s seconds to roll on %s"] = "Você tem %s segundos para rolar em %s",
        ["Stop your rolls!"] = "Parem as rolagens!",
        ["%s seconds to roll"] = "%s segundos para rolar",
        ["This item was reserved by: %s"] = "Este item foi reservado por: %s",
        ["These players have the highest %s prio: %s"] = "Estes jogadores têm a maior prioridade %s: %s", -- First %s can be TMB/DFT/CPR

        --[[ TradeWindow / Trade ]]
        ["I tried to trade you, but was unsuccessful - trade me for ${item} asap!"] = "Tentei trocar com você, mas não consegui - negocie comigo por ${item} o quanto antes!",
        ["%s to %s"] = "%s para %s",
        ["to %s"] = "para %s",
        ["I gave %s"] = "Dei %s",
        ["I gave %s to %s"] = "Dei %s para %s",
        ["I gave %sx%s"] = "Dei %sx%s", -- I gave [item]x3
        ["I enchanted %s with %s for %s"] = "Encantei %s com %s por %s",
        ["I enchanted %s with %s for %s and gave %s"] = "Encantei %s com %s por %s e dei %s",
        ["I enchanted %s with %s for %s and received %s"] = "Encantei %s com %s por %s e recebi %s",
        ["to %s and enchanted their %s with %s"] = "para %s e encantou o(a) %s dele(a) com %s",
        ["%s to %s and enchanted their %s with %s"] = "%s para %s e encantou o(a) %s dele(a) com %s",
        ["%s enchanted my %s with %s"] = "%s encantou meu(minha) %s com %s",
        ["%s enchanted my %s with %s and gave me %s"] = "%s encantou meu(minha) %s com %s e me deu %s",
        ["%s enchanted my %s with %s for %s"] = "%s encantou meu(minha) %s com %s por %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s"] = "%s encantou meu(minha) %s com %s e eu encantei o(a) %s dele(a) com %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s. I also gave him %s"] = "%s encantou meu(minha) %s com %s e eu encantei o(a) %s dele(a) com %s. Também dei a ele(a) %s",
        ["%s enchanted my %s with %s and gave me %s. I enchanted their %s with %s"] = "%s encantou meu(minha) %s com %s e me deu %s. Eu encantei o(a) %s dele(a) com %s",
        ["%s from %s"] = "%s de %s",
        ["from %s"] = "de %s",
        ["I received %s"] = "Recebi %s",
        ["I received %s from %s"] = "Recebi %s de %s",
        ["I received %sx%s"] = "Recebi %sx%s", -- I gave [item]x3
        ["from %s and got my %s enchanted with %s"] = "de %s e meu(minha) %s foi encantado(a) com %s",
        ["%s from %s and got my %s enchanted with %s"] = "%s de %s e meu(minha) %s foi encantado(a) com %s",

        --[[ AWARD ]]
        ["Random winner for %s selected (%s)"] = "Vencedor aleatório de %s sorteado (%s)", -- First %s is item, second %s is player,
        [" (LC votes: %s)"] = " (votos do CS: %s)",
        ["Gargul Master Loot: %s rolled %s on %s instead of passing"] = "Gargul Master Loot: %s rolou %s em %s em vez de passar",
        ["Hi ${player}, your ${cut} cut has arrived! - Gargul"] = "Oi ${player}, sua parte de ${cut} chegou! - Gargul",
    },

    --[[ ruRU
        These translations where provided by
        - KartonArmadon
    ]]
    ruRU = {
        ["Gargul Master Loot: %s goes to %s, picked at random out of %d players"] = "Gargul Master Loot: %s достаётся игроку %s, случайный выбор из %d игроков",
        ["Gargul Master Loot: %s wasn't assigned in time, %s keeps it"] = "Gargul Master Loot: %s не назначен вовремя, его забирает %s",
        ["Pass"] = "Пас",
        ["I'm using Gargul to distribute loot. It makes rolling easier so be sure to try it out!"] = "Я использую Gargul для раздачи добычи. С ним роллы проще, советую попробовать!",

        --[[ BAG CHECK ]]
        ["Missing %s: %s"] = "Не хватает %s: %s", -- First %s = item, second %s is a list of players
        ["No bag check answer from: %s"] = "Нет ответа на проверку сумок от: %s",

        --[[ VERSION CHECK ]]
        ["Gargul missing for:"] = "Нет Gargul у:",
        ["Gargul outdated for:"] = "Gargul устарел у:",
        ["The following players were offline:"] = "Следующих игроков не было в сети:",

        --[[ ITEM AWARDED ]]
        ["%s was awarded to %s. Congrats!"] = "%s достаётся %s. Поздравляю!",
        ["%s was awarded to %s for %s points. Congrats!"] = "%s достаётся %s за %s очк. Поздравляю!",
        ["%s was awarded to %s for %s. Congrats!"] = "%s достаётся %s за %s. Поздравляю!",
        [" %s now has +%s"] = " У %s теперь +%s",

        --[[ TRADE DETAILS ]]
        ["I gave %s to %s"] = "Я отдал %s игроку %s",
        ["I deleted a gold trade in which I gave %s to %s"] = "Я удалил передачу золота: я отдал %s игроку %s",
        ["I restored a gold trade in which I gave %s to %s"] = "Я восстановил передачу золота: я отдал %s игроку %s",
        ["I received %s from %s"] = "Я получил %s от %s",
        ["I deleted a gold trade in which I received %s from %s"] = "Я удалил передачу золота: я получил %s от %s",
        ["I restored a gold trade in which I received %s from %s"] = "Я восстановил передачу золота: я получил %s от %s",

        --[[ TRADE TIME ]]
        ["I have the following items left to trade"] = "У меня остались предметы для обмена",
        ["%s [BoE]"] = "%s [BoE]",

        --[[ BOOSTED ROLLS ]]
        ["Your %s roll is /rnd %d-%d%s"] = "Твой ролл %s: /rnd %d-%d%s",
        ["Player %s's %s roll is /rnd %d-%d%s"] = "Ролл %s игрока %s: /rnd %d-%d%s",
        ["(default)"] = "(по умолчанию)",

        --[[ PLUS ONES ]]
        ["+"] = "+",
        ["Your +1 total is %d"] = "Твоя сумма +1: %d",
        ["Player %s's +1 total is %d"] = "Сумма +1 игрока %s: %d",

        --[[ GDKP ]]
        ["I owe you %s. Enjoy!"] = "Я должен тебе %s. Приятного!",
        ["You owe me %s. Thank you!"] = "Ты должен мне %s. Спасибо!",
        ["Pot was updated, it now holds %s"] = "Банк обновлён, теперь в нём %s",
        ["Pot was updated after deleting an auction, it now holds %s"] = "Банк обновлён после удаления аукциона, теперь в нём %s",
        ["Pot was updated after restoring an auction, it now holds %s"] = "Банк обновлён после восстановления аукциона, теперь в нём %s",
        ["I removed %s awarded to %s for %s"] = "Я отменил выдачу %s игроку %s за %s",
        ["I restored %s awarded to %s for %s"] = "Я восстановил выдачу %s игроку %s за %s",
        ["I removed %s from the pot"] = "Я убрал %s из банка",
        ["I added %s back to the pot"] = "Я вернул %s в банк",
        ["The pot now holds %s"] = "В банке сейчас %s",
        ["%s is the highest bidder - %s"] = "Лучшая ставка у %s - %s",
        ["Final Call on %s: %s seconds left to bid!"] = "Последний шанс на %s: осталось %s сек. на ставки!",
        ["Bid denied, the minimum bid is %s"] = "Ставка отклонена, минимальная ставка: %s",
        ["Bid on %s. Minimum is %s - increment is %s. Use raid chat!"] = "Ставки на %s. Минимум %s, шаг %s. Пишите в рейд-чат!",
        ["Stop your bids!"] = "Хватит ставок!",
        ["%s seconds to bid"] = "%s сек. на ставки",
        ["Total Pot: %s"] = "Общий банк: %s",
        ["Base cut: %s"] = "Базовая доля: %s",

        --[[ MULTIAUCTION ]]
        ["I started a bidding session. Can't see it? Make sure to download/update Gargul!"] = "Я начал аукцион. Не видите его? Скачайте/обновите Gargul!",
        ["I resumed a previous bidding session, double check your bids!"] = "Я возобновил прошлый аукцион, проверьте свои ставки!",
        ["I added %s item(s) to the auction for a total of %s"] = "Я добавил в аукцион предметов: %s, на сумму %s",
        ["Multi-auction finished. The pot now holds %s"] = "Мультиаукцион завершён. В банке теперь %s",

        --[[ SOFTRES ]]
        ["You reserved %s"] = "Ты зарезервировал %s", -- %s is a summary of all items or the ["%s (%sx)"] format (if more than 1 reserve)
        ["%s (%sx)"] = "%s (%sx)", -- First %s = item, second %s is times reserved if higher than 1
        ["It seems like you didn't soft-reserve anything yet, check the soft-res sheet or ask your loot master"] = "Похоже, ты пока ничего не зарезервировал. Проверь таблицу софт-резервов или спроси ответственного за добычу",
        ["%s (This item is hard-reserved!)"] = "%s (предмет в хард-резерве!)",
        ["Reserved by: %s"] = "Резерв: %s",
        ["Missing soft-reserves from: %s"] = "Нет софт-резерва у: %s",
        ["You only reserved %s of %s items, add the rest on softres.it"] = "Ты зарезервировал только %s из %s предметов, добавь остальное на softres.it",
        ["I just imported soft-reserves into Gargul. Whisper !sr to double-check your reserves!"] = "Я только что импортировал софт-резервы в Gargul. Шепните мне !sr, чтобы проверить свои резервы!",

        --[[ THATSMYBIS ]]
        ["TMB Wishlist: %s"] = "Вишлист TMB: %s",
        ["%s Priority: %s"] = "%s Приоритет: %s", -- First %s can be TMB/DFT/CPR

        --[[ PACKMULE ]]
        ["%s was set as disenchanter"] = "%s назначен дизенчантером",
        ["%s will be disenchanted by %s"] = "%s будет распылён игроком %s",

        --[[ ROLLING ]]
        ["You have %s seconds to roll on %s"] = "У тебя %s сек., чтобы кинуть ролл на %s",
        ["Stop your rolls!"] = "Хватит роллить!",
        ["%s seconds to roll"] = "%s сек. на ролл",
        ["This item was reserved by: %s"] = "Этот предмет зарезервировали: %s",
        ["These players have the highest %s prio: %s"] = "Наивысший приоритет %s у игроков: %s", -- First %s can be TMB/DFT/CPR

        --[[ TradeWindow / Trade ]]
        ["I tried to trade you, but was unsuccessful - trade me for ${item} asap!"] = "Я пытался торговать с тобой, но не вышло - открой обмен со мной за ${item} как можно скорее!",
        ["%s to %s"] = "%s -> %s",
        ["to %s"] = "кому: %s",
        ["I gave %s"] = "Я отдал %s",
        ["I gave %s to %s"] = "Я отдал %s игроку %s",
        ["I gave %sx%s"] = "Я отдал %sx%s", -- I gave [item]x3
        ["I enchanted %s with %s for %s"] = "Я зачаровал %s чарой %s за %s",
        ["I enchanted %s with %s for %s and gave %s"] = "Я зачаровал %s чарой %s за %s и отдал %s",
        ["I enchanted %s with %s for %s and received %s"] = "Я зачаровал %s чарой %s за %s и получил %s",
        ["to %s and enchanted their %s with %s"] = "%s, и зачаровал его %s чарой %s",
        ["%s to %s and enchanted their %s with %s"] = "%s кому: %s, и зачаровал его %s чарой %s",
        ["%s enchanted my %s with %s"] = "%s зачаровал мой %s чарой %s",
        ["%s enchanted my %s with %s and gave me %s"] = "%s зачаровал мой %s чарой %s и дал мне %s",
        ["%s enchanted my %s with %s for %s"] = "%s зачаровал мой %s чарой %s за %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s"] = "%s зачаровал мой %s чарой %s, а я зачаровал его %s чарой %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s. I also gave him %s"] = "%s зачаровал мой %s чарой %s, а я зачаровал его %s чарой %s. Ещё я дал ему %s",
        ["%s enchanted my %s with %s and gave me %s. I enchanted their %s with %s"] = "%s зачаровал мой %s чарой %s и дал мне %s. Я зачаровал его %s чарой %s",
        ["%s from %s"] = "%s от %s",
        ["from %s"] = "от %s",
        ["I received %s"] = "Я получил %s",
        ["I received %s from %s"] = "Я получил %s от %s",
        ["I received %sx%s"] = "Я получил %sx%s", -- I gave [item]x3
        ["from %s and got my %s enchanted with %s"] = "от %s, и мой %s зачарован чарой %s",
        ["%s from %s and got my %s enchanted with %s"] = "%s от %s, и мой %s зачарован чарой %s",

        --[[ AWARD ]]
        ["Random winner for %s selected (%s)"] = "Случайный победитель на %s: %s", -- First %s is item, second %s is player,
        [" (LC votes: %s)"] = " (голоса СД: %s)",
        ["Gargul Master Loot: %s rolled %s on %s instead of passing"] = "Gargul Master Loot: %s бросил %s на %s вместо паса",
        ["Hi ${player}, your ${cut} cut has arrived! - Gargul"] = "Привет, ${player}, твоя доля ${cut} отправлена! - Gargul",
    },

    --[[ zhTW ]]
    zhTW = {
        ["Gargul Master Loot: %s goes to %s, picked at random out of %d players"] = "Gargul 主拾取：%s 分給 %s，從 %d 名玩家中隨機選出",
        ["Gargul Master Loot: %s wasn't assigned in time, %s keeps it"] = "Gargul 主拾取：%s 未及時分配，由 %s 取得",
        ["Pass"] = "放棄",
        ["I'm using Gargul to distribute loot. It makes rolling easier so be sure to try it out!"] = "我用 Gargul 分配戰利品，擲骰更輕鬆，推薦你試試！",

        --[[ BAG CHECK ]]
        ["Missing %s: %s"] = "缺少 %s：%s", -- First %s = item, second %s is a list of players
        ["No bag check answer from: %s"] = "未回應背包檢查：%s",

        --[[ VERSION CHECK ]]
        ["Gargul missing for:"] = "未安裝 Gargul：",
        ["Gargul outdated for:"] = "Gargul 版本過舊：",
        ["The following players were offline:"] = "以下玩家離線：",

        --[[ ITEM AWARDED ]]
        ["%s was awarded to %s. Congrats!"] = "%s 分配給 %s。恭喜！",
        ["%s was awarded to %s for %s points. Congrats!"] = "%s 分配給 %s，花費 %s 點。恭喜！",
        ["%s was awarded to %s for %s. Congrats!"] = "%s 分配給 %s，價格 %s。恭喜！",
        [" %s now has +%s"] = "%s 目前為 +%s",

        --[[ TRADE DETAILS ]]
        ["I gave %s to %s"] = "我把 %s 給了 %s",
        ["I deleted a gold trade in which I gave %s to %s"] = "我刪除了一筆金幣交易：付出 %s，對象 %s",
        ["I restored a gold trade in which I gave %s to %s"] = "我還原了一筆金幣交易：付出 %s，對象 %s",
        ["I received %s from %s"] = "我收到了 %s，來自 %s",
        ["I deleted a gold trade in which I received %s from %s"] = "我刪除了一筆金幣交易：收到 %s，來自 %s",
        ["I restored a gold trade in which I received %s from %s"] = "我還原了一筆金幣交易：收到 %s，來自 %s",

        --[[ TRADE TIME ]]
        ["I have the following items left to trade"] = "我還有以下物品待交易",
        ["%s [BoE]"] = "%s [裝綁]",

        --[[ BOOSTED ROLLS ]]
        ["Your %s roll is /rnd %d-%d%s"] = "你的 %s 擲骰為 /rnd %d-%d%s",
        ["Player %s's %s roll is /rnd %d-%d%s"] = "玩家 %s 的 %s 擲骰為 /rnd %d-%d%s",
        ["(default)"] = "（預設）",

        --[[ PLUS ONES ]]
        ["+"] = "+",
        ["Your +1 total is %d"] = "你的 +1 總數為 %d",
        ["Player %s's +1 total is %d"] = "玩家 %s 的 +1 總數為 %d",

        --[[ GDKP ]]
        ["I owe you %s. Enjoy!"] = "我欠你 %s。請收下！",
        ["You owe me %s. Thank you!"] = "你欠我 %s。謝謝！",
        ["Pot was updated, it now holds %s"] = "獎池已更新，目前有 %s",
        ["Pot was updated after deleting an auction, it now holds %s"] = "刪除拍賣後獎池已更新，目前有 %s",
        ["Pot was updated after restoring an auction, it now holds %s"] = "還原拍賣後獎池已更新，目前有 %s",
        ["I removed %s awarded to %s for %s"] = "我移除了 %s 的分配（得主 %s，價格 %s）",
        ["I restored %s awarded to %s for %s"] = "我還原了 %s 的分配（得主 %s，價格 %s）",
        ["I removed %s from the pot"] = "我從獎池扣除 %s",
        ["I added %s back to the pot"] = "我將 %s 加回獎池",
        ["The pot now holds %s"] = "獎池目前有 %s",
        ["%s is the highest bidder - %s"] = "%s 是最高出價者 - %s",
        ["Final Call on %s: %s seconds left to bid!"] = "%s 最後叫價：剩 %s 秒！",
        ["Bid denied, the minimum bid is %s"] = "出價無效，最低出價為 %s",
        ["Bid on %s. Minimum is %s - increment is %s. Use raid chat!"] = "競標 %s。最低 %s，加價幅度 %s。請在團隊頻道出價！",
        ["Stop your bids!"] = "停止出價！",
        ["%s seconds to bid"] = "%s 秒內出價",
        ["Total Pot: %s"] = "獎池總額：%s",
        ["Base cut: %s"] = "基本分成：%s",

        --[[ MULTIAUCTION ]]
        ["I started a bidding session. Can't see it? Make sure to download/update Gargul!"] = "我開始了競標。看不到嗎？請下載/更新 Gargul！",
        ["I resumed a previous bidding session, double check your bids!"] = "我恢復了先前的競標，請再確認你的出價！",
        ["I added %s item(s) to the auction for a total of %s"] = "我將 %s 件物品加入拍賣，共計 %s",
        ["Multi-auction finished. The pot now holds %s"] = "多重拍賣結束，獎池目前有 %s",

        --[[ SOFTRES ]]
        ["You reserved %s"] = "你預留了 %s", -- %s is a summary of all items or the ["%s (%sx)"] format (if more than 1 reserve)
        ["%s (%sx)"] = "%s (%sx)", -- First %s = item, second %s is times reserved if higher than 1
        ["It seems like you didn't soft-reserve anything yet, check the soft-res sheet or ask your loot master"] = "你似乎還沒有軟預留任何物品，請查看軟預留表或詢問拾取負責人",
        ["%s (This item is hard-reserved!)"] = "%s（此物品為硬性預留！）",
        ["Reserved by: %s"] = "預留者：%s",
        ["Missing soft-reserves from: %s"] = "尚未軟預留：%s",
        ["You only reserved %s of %s items, add the rest on softres.it"] = "你只預留了 %s / %s 件物品，請到 softres.it 補齊剩餘的預留",
        ["I just imported soft-reserves into Gargul. Whisper !sr to double-check your reserves!"] = "我剛把軟預留匯入 Gargul。密語 !sr 可確認你的預留！",

        --[[ THATSMYBIS ]]
        ["TMB Wishlist: %s"] = "TMB 願望清單：%s",
        ["%s Priority: %s"] = "%s 優先：%s", -- First %s can be TMB/DFT/CPR

        --[[ PACKMULE ]]
        ["%s was set as disenchanter"] = "%s 已被設為分解者",
        ["%s will be disenchanted by %s"] = "%s 將由 %s 分解",

        --[[ ROLLING ]]
        ["You have %s seconds to roll on %s"] = "你有 %s 秒對 %s 擲骰",
        ["Stop your rolls!"] = "停止擲骰！",
        ["%s seconds to roll"] = "%s 秒內擲骰",
        ["This item was reserved by: %s"] = "此物品預留者：%s",
        ["These players have the highest %s prio: %s"] = "以下玩家的 %s 優先度最高：%s", -- First %s can be TMB/DFT/CPR

        --[[ TradeWindow / Trade ]]
        ["I tried to trade you, but was unsuccessful - trade me for ${item} asap!"] = "我嘗試與你交易但失敗了，請盡快與我交易 ${item}！",
        ["%s to %s"] = "%s 給 %s",
        ["to %s"] = "給 %s",
        ["I gave %s"] = "我給了 %s",
        ["I gave %s to %s"] = "我把 %s 給了 %s",
        ["I gave %sx%s"] = "我給了 %sx%s", -- I gave [item]x3
        ["I enchanted %s with %s for %s"] = "我將 %s 附魔為 %s，對象：%s",
        ["I enchanted %s with %s for %s and gave %s"] = "我將 %s 附魔為 %s，對象：%s，並給了 %s",
        ["I enchanted %s with %s for %s and received %s"] = "我將 %s 附魔為 %s，對象：%s，並收到 %s",
        ["to %s and enchanted their %s with %s"] = "給 %s，並將他的 %s 附魔為 %s",
        ["%s to %s and enchanted their %s with %s"] = "%s 給 %s，並將他的 %s 附魔為 %s",
        ["%s enchanted my %s with %s"] = "%s 將我的 %s 附魔為 %s",
        ["%s enchanted my %s with %s and gave me %s"] = "%s 將我的 %s 附魔為 %s，並給了我 %s",
        ["%s enchanted my %s with %s for %s"] = "%s 將我的 %s 附魔為 %s，對價 %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s"] = "%s 將我的 %s 附魔為 %s，我將他的 %s 附魔為 %s",
        ["%s enchanted my %s with %s and I enchanted their %s with %s. I also gave him %s"] = "%s 將我的 %s 附魔為 %s，我將他的 %s 附魔為 %s。我另外給了他 %s",
        ["%s enchanted my %s with %s and gave me %s. I enchanted their %s with %s"] = "%s 將我的 %s 附魔為 %s，並給了我 %s。我將他的 %s 附魔為 %s",
        ["%s from %s"] = "%s 來自 %s",
        ["from %s"] = "來自 %s",
        ["I received %s"] = "我收到了 %s",
        ["I received %s from %s"] = "我收到了 %s，來自 %s",
        ["I received %sx%s"] = "我收到了 %sx%s", -- I gave [item]x3
        ["from %s and got my %s enchanted with %s"] = "來自 %s，我的 %s 被附魔為 %s",
        ["%s from %s and got my %s enchanted with %s"] = "%s 來自 %s，我的 %s 被附魔為 %s",

        --[[ AWARD ]]
        ["Random winner for %s selected (%s)"] = "已隨機選出 %s 的得主（%s）", -- First %s is item, second %s is player,
        [" (LC votes: %s)"] = "（議會票數：%s）",
        ["Gargul Master Loot: %s rolled %s on %s instead of passing"] = "Gargul 主拾取：%s 擲出 %s（物品 %s），未選擇放棄",
        ["Hi ${player}, your ${cut} cut has arrived! - Gargul"] = "嗨 ${player}，你的 ${cut} 分成已送達！- Gargul",
    },
};

L.CHAT.esMX = L.CHAT.esES;