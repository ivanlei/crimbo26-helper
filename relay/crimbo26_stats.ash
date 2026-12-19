// One character, one KoL day. Only the summary crosses the relay boundary.
// Counts are stored in gem order, followed by adventures and the last receipt.
string [int] gem_keys = split_string("diamond ruby sapphire emerald hematite amethyst", " ");

void seed_day(int [string] totals, string log_text) {
	// Keep only adjacent rewards from a known gathering encounter. Count
	// one adventure per ordinary encounter even when a vein yields a mix.
	string drop = "You acquire (?:an item: )?(?:([0-9,]+) )?Hell "
		+ "(diamond|rub(?:y|ies)|sapphire|emerald|hematite|amethyst)s?(?: \\(([0-9,]+)\\))?[ \\t]*";
	matcher encounter = create_matcher(
		"(?im)^Encounter: (?:A |An |The )?(?:Pile of (?:Hot|Cold|Stench|Spooky|Sleaze) Gems|Gem Vein|Giant Vein of Gems)[ \\t]*\\r?\\n"
		+ "(?:(?:[ \\t]*|Preference [^\\r\\n]*|Took choice [0-9][^\\r\\n]*|choice[.? ][^\\r\\n]*)\\r?\\n){0,8}"
		+ drop + "(?:\\r?\\n" + drop + "){0,5}$", log_text);
	while (encounter.find()) {
		matcher receipt = create_matcher("(?im)^" + drop + "$", encounter.group(0));
		while (receipt.find()) {
			string key = receipt.group(2).to_lower_case().replace_string("rubies", "ruby");
			totals[key] += max(1, receipt.group(1).to_int(), receipt.group(3).to_int());
		}
		totals["adv"] += 1;
	}
}

void main() {
	if (my_hash() == "" || form_field("pwd") != my_hash()) {
		write("{}");
		return;
	}
	string key = "_crimbo26GemYield";
	string day = rollover().to_string();
	string raw = get_property(key);
	string [int] parts = split_string(raw, ":");
	int [string] totals;
	foreach i, gem in gem_keys totals[gem] = 0;
	totals["adv"] = 0;
	string previous = "-";
	boolean fresh = raw == "" || parts[0] != day;
	if (fresh) {
		seed_day(totals, session_logs(1)[0]);
	} else {
		if (count(parts) != 9) {
			write("{}");
			return;
		}
		foreach i, gem in gem_keys totals[gem] = parts[i+1].to_int();
		totals["adv"] = parts[7].to_int();
		previous = parts[8];
	}
	string op = form_field("op");
	if (op == "add") {
		string tag = form_field("tag");
		if (fresh || form_field("day") != day || !create_matcher("^[a-z0-9-]{1,60}$", tag).find()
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
	packed += ":" + totals["adv"] + ":" + previous;
	if (packed != raw) set_property(key, packed);
	totals["day"] = rollover();
	write(to_json(totals));
}
