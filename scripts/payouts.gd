extends RefCounted
## Реестр выплат FOCL Studio: 60% от покупки шмота автора уходит автору.
## Баланс автора копится здесь, вывод от 100 Focls - ПОДТВЕРЖДАЕТ АДМИН
## (команды консоли payouts / payout_approve), после чего при входе автора
## сумма зачисляется на его аккаунт. Файл подписан - подделка = бан.

const PAYOUT_PATH := "user://payouts.json"
const PAYOUT_SALT := "FOCL::payouts::v1::9d21"
const WITHDRAW_MIN := 100.0
const AUTHOR_SHARE := 0.6  # 60% от покупки шмота студии уходит автору

static var _seq := 0


static func royalty(price: int) -> int:
	return int(round(price * AUTHOR_SHARE))


static func sign_ledger(data: Dictionary) -> String:
	# каноническая строка: не зависит от int/float после JSON-раунтрипа
	var bal_pairs := []
	var bal: Dictionary = data.get("balances", {})
	for k in bal.keys():
		bal_pairs.append("%s=%d" % [k, int(bal[k])])
	bal_pairs.sort()
	var wd_pairs := []
	var wds: Dictionary = data.get("withdrawals", {})
	for k in wds.keys():
		var w: Dictionary = wds[k]
		wd_pairs.append("%s:%s:%d:%s" % [k, str(w.get("author", "")), int(w.get("amount", 0)), str(w.get("status", ""))])
	wd_pairs.sort()
	var raw := "%s|bal:%s|wd:%s|seq:%d" % [PAYOUT_SALT, ",".join(bal_pairs), ",".join(wd_pairs), int(data.get("seq", 0))]
	return raw.sha256_text().substr(0, 32)


static func read() -> Dictionary:
	var out := {"balances": {}, "withdrawals": {}, "seq": 0}
	if not FileAccess.file_exists(PAYOUT_PATH):
		return out
	var f := FileAccess.open(PAYOUT_PATH, FileAccess.READ)
	var raw := f.get_as_text()
	f.close()
	if raw.strip_edges() == "":
		return out  # пустой файл - чистый лист (без спама ошибок парса)
	var data = JSON.parse_string(raw)
	if data == null:
		# пустой/битый файл (например, после сбоя записи) - начинаем с чистого листа
		if raw.strip_edges() != "":
			print("[Payouts] файл выплат не читается - сброшен")
		return out
	var expect := sign_ledger(data.get("data", {}))
	var actual := str(data.get("sig", ""))
	if actual != expect:
		print("[dbg sig] expect=", expect, " actual=", actual)
		return {"__tampered__": true}
	var d: Dictionary = data.get("data", {})
	out["balances"] = d.get("balances", {})
	out["withdrawals"] = d.get("withdrawals", {})
	out["seq"] = int(d.get("seq", 0))
	return out


static func write(data: Dictionary) -> void:
	var payload := {"balances": data.get("balances", {}), "withdrawals": data.get("withdrawals", {}), "seq": int(data.get("seq", 0))}
	var f := FileAccess.open(PAYOUT_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify({"data": payload, "sig": sign_ledger(payload)}))
		f.close()


static func verify_sig() -> bool:
	var d := read()
	return not d.has("__tampered__")


static func credit(author: String, amount: int) -> void:
	var d := read()
	print("[dbg] credit read: ", d)
	if d.has("__tampered__"):
		print("[dbg] tampered!")
		return
	var bal: Dictionary = d["balances"]
	print("[dbg] bal dict: ", bal)
	bal[author] = int(bal.get(author, 0)) + amount
	print("[dbg] after mutate: ", d)
	write(d)
	print("[dbg] written, file exists: ", FileAccess.file_exists(PAYOUT_PATH))


static func balance(author: String) -> int:
	return int(read().get("balances", {}).get(author, 0))


## Заявка на вывод: минимум 100 Focls и не больше баланса.
static func request_withdraw(author: String, amount: int) -> String:
	var d := read()
	if d.has("__tampered__"):
		return ""
	if amount < int(WITHDRAW_MIN):
		return ""
	var bal: Dictionary = d["balances"]
	if int(bal.get(author, 0)) < amount:
		return ""
	d["seq"] = int(d.get("seq", 0)) + 1
	var wid := "w%d" % int(d["seq"])
	bal[author] = int(bal.get(author, 0)) - amount
	var wds: Dictionary = d["withdrawals"]
	wds[wid] = {"author": author, "amount": amount, "status": "pending", "claimed": false, "at": Time.get_datetime_string_from_system()}
	write(d)
	return wid


static func approve(wid: String) -> Dictionary:
	var d := read()
	if d.has("__tampered__"):
		return {}
	var wds: Dictionary = d["withdrawals"]
	if not wds.has(wid):
		return {}
	var w: Dictionary = wds[wid]
	if str(w.get("status", "")) != "pending":
		return {}
	w["status"] = "paid"
	w["claimed"] = false
	write(d)
	return w


## При входе автора: подтверждённые выплаты зачисляются на его аккаунт.
static func claim_for(nick: String) -> int:
	var d := read()
	if d.has("__tampered__"):
		return 0
	var total := 0
	var wds: Dictionary = d["withdrawals"]
	for wid in wds.keys():
		var w: Dictionary = wds[wid]
		if str(w.get("author", "")) == nick and str(w.get("status", "")) == "paid" and not bool(w.get("claimed", false)):
			total += int(w.get("amount", 0))
			w["claimed"] = true
	if total > 0:
		write(d)
	return total


static func list_pending() -> Array:
	var res: Array = []
	var wds: Dictionary = read().get("withdrawals", {})
	for wid in wds.keys():
		if str(wds[wid].get("status", "")) == "pending":
			res.append({"wid": wid, "author": wds[wid].get("author", ""), "amount": wds[wid].get("amount", 0)})
	return res


## Обработка заявок из файлов студии (user://games/withdraw_requests.jsonl).
## Возвращает число обработанных заявок.
static func process_studio_requests() -> int:
	var path := "user://games/withdraw_requests.jsonl"
	if not FileAccess.file_exists(path):
		return 0
	var f := FileAccess.open(path, FileAccess.READ)
	var kept: Array = []
	var processed := 0
	while not f.eof_reached():
		var line := f.get_line().strip_edges()
		if line == "":
			continue
		var e = JSON.parse_string(line)
		var author := str(e.get("author", "")) if e is Dictionary else ""
		var amount := int(e.get("amount", 0)) if e is Dictionary else 0
		var wid := request_withdraw(author, amount)
		if wid != "":
			processed += 1
			print("[Hub] заявка на вывод принята: %s, %d Focls (%s)" % [author, amount, wid])
		else:
			kept.append(line)
	f.close()
	if processed > 0:
		var out := ""
		for k in kept:
			out += k + "\n"
		var wf := FileAccess.open(path, FileAccess.WRITE)
		wf.store_string(out)
		wf.close()
	return processed
