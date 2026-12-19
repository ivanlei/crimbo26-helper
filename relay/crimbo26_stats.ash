// One character, one KoL day. Only the summary crosses the relay boundary.
// Counts are stored in gem order, followed by adventures, last receipt and format version.
string [int] gem_keys = split_string("diamond ruby sapphire emerald hematite amethyst", " ");

// A legacy run sometimes advanced the adventure count while recording no
// gems. Only trust a same-day transition immediately following this reward.
int missed_turn(string tail, string day, int limit) {
	matcher change = create_matcher("^\\r?\\n(?:(?:[ \\t]*|Preference (?!_crimbo26GemYield )[^\\r\\n]*)\\r?\\n){0,8}"
		+ "Preference _crimbo26GemYield changed from ([^\\s]+) to ([^\\s]+)", tail);
	if (!change.find()) return 0;
	string [int] old = split_string(change.group(1), ":");
	string [int] next = split_string(change.group(2), ":");
	if (count(old) != 9 || count(next) != 9 || old[0] != day || next[0] != day) return 0;
	foreach i, gem in gem_keys if (old[i+1] != next[i+1]) return 0;
	int n = next[7].to_int();
	return n == old[7].to_int() + 1 && n <= limit ? n : 0;
}

// Seed a new day or reconcile a pre-inventory counter once on upgrade.
void seed_day(int [string] totals, string log_text, string day, boolean repair) {
	int [string] logged;
	boolean [int] restored;
	// Keep only adjacent rewards from a known gathering encounter. Count
	// one adventure per ordinary encounter even when a vein yields a mix.
	string drop = "You acquire (?:an item: )?(?:([0-9,]+) )?Hell "
		+ "(diamond|rub(?:y|ies)|sapphire|emerald|hematite|amethyst)s?(?: \\(([0-9,]+)\\))?[ \\t]*";
	matcher encounter = create_matcher(
		"(?im)^Encounter: (?:A |An |The )?(?:Pile of (?:Hot|Cold|Stench|Spooky|Sleaze) Gems|Gem Vein|Giant Vein of Gems)[ \\t]*\\r?\\n"
		+ "(?:(?:[ \\t]*|Preference [^\\r\\n]*|Took choice [0-9][^\\r\\n]*|choice[.? ][^\\r\\n]*)\\r?\\n){0,8}"
		+ drop + "(?:\\r?\\n" + drop + "){0,5}$", log_text);
	while (encounter.find()) {
		int n = 0;
		if (repair && encounter.group(0).to_lower_case().contains_text("vein")) {
			int offset = encounter.end();
			n = missed_turn(log_text.substring(offset, min(offset + 1500, log_text.length())), day, totals["adv"]);
		}
		matcher receipt = create_matcher("(?im)^" + drop + "$", encounter.group(0));
		while (receipt.find()) {
			string key = receipt.group(2).to_lower_case().replace_string("rubies", "ruby");
			int amount = max(1, receipt.group(1).to_int(), receipt.group(3).to_int());
			logged[key] += amount;
			if (n > 0 && !restored[n]) totals[key] += amount;
		}
		if (n > 0) restored[n] = true;
		logged["adv"] += 1;
	}
	// Logs may lack preference messages. Use each complete logged count as
	// a lower bound. Never add the entire log to an existing counter.
	foreach key, amount in logged totals[key] = max(totals[key], amount);
}

void main() {
	if (my_hash() == "" || form_field("pwd") != my_hash()) {
		write("{}");
		return;
	}
	string op = form_field("op");
	if (op == "inventory") {
		int [string] contents;
		foreach i, gem in gem_keys {
			item it = to_item("Hell " + gem);
			if (it == $item[none]) {
				write("{}");
				return;
			}
			contents[gem] = item_amount(it);
		}
		contents["turns"] = turns_played();
		contents["adventures"] = my_adventures();
		write(to_json(contents));
		return;
	}
	string key = "_crimbo26GemYield";
	int reset = rollover();
	if (reset <= 0) {
		write("{}");
		return;
	}
	string day = reset.to_string();
	string raw = get_property(key);
	string [int] parts = split_string(raw, ":");
	int [string] totals;
	foreach i, gem in gem_keys totals[gem] = 0;
	totals["adv"] = 0;
	string previous = "-";
	// Keep a single day key if a status refresh shifts the rollover estimate
	// by a few seconds. A real new day's timestamp advances by about 24 hours.
	int shift = parts[0].to_int() - reset;
	if (raw != "" && shift >= -60 && shift <= 60) day = parts[0];
	boolean fresh = raw == "" || parts[0] != day;
	boolean seeded = fresh || (op == "load" && (count(parts) == 9 || parts[9] == "2"));
	if (fresh) {
		seed_day(totals, session_logs(1)[0], day, false);
	} else {
		if (count(parts) != 9 && !(count(parts) == 10 && (parts[9] == "2" || parts[9] == "3"))) {
			write("{}");
			return;
		}
		foreach i, gem in gem_keys totals[gem] = parts[i+1].to_int();
		totals["adv"] = parts[7].to_int();
		previous = parts[8];
		// Old builds could stop saving in the middle of a wave. Reconcile once
		// on upgrade, using the log as a floor, never adding the whole day.
		if (seeded) seed_day(totals, session_logs(1)[0], day, count(parts) == 9);
	}
	if (op == "add") {
		string tag = form_field("tag");
		if (fresh || form_field("day") != day) {
			write("{\"error\":\"rollover\"}");
			return;
		}
		if (!create_matcher("^[a-z0-9-]{1,60}$", tag).find()
				|| !create_matcher("^[1-9][0-9]{0,2}$", form_field("adv")).find()) {
			write("{}");
			return;
		}
		if (tag != previous) {
			foreach i, gem in gem_keys {
				string value = form_field(gem);
				if (!create_matcher("^[0-9]{1,7}$", value).find()) {
					write("{}");
					return;
				}
				totals[gem] += value.to_int();
			}
			totals["adv"] += form_field("adv").to_int();
			previous = tag;
		}
	} else if (op != "load") {
		write("{}");
		return;
	}
	string packed = day;
	foreach i, gem in gem_keys {
		packed += ":" + totals[gem];
	}
	packed += ":" + totals["adv"] + ":" + previous + ":3";
	if (packed != raw) set_property(key, packed);
	totals["day"] = day.to_int();
	totals["player"] = my_id().to_int();
	if (seeded) totals["seeded"] = 1;
	if (op == "load" && previous != "-" && form_field("check") == previous) totals["ack"] = 1;
	write(to_json(totals));
}
