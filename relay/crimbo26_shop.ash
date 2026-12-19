// One relay interpreter serializes settings changes and purchases. All limits
// come from character preferences. The page can request a level, never an item.
record shop_reply {
	string state;
	string message;
	boolean enabled;
	boolean casts;
	boolean skip;
	int perpile;
	int daily;
	int fallback;
	int charged;
	int level;
};

int whole(string raw, int ceiling) {
	if (!create_matcher("^[0-9]{1,9}$", raw).find()) return -1;
	int n = raw.to_int();
	return n <= ceiling ? n : -1;
}

int pref_number(string key, int ceiling) {
	string raw = get_property(key);
	return raw == "" ? 0 : whole(raw, ceiling);
}

shop_reply settings() {
	shop_reply r;
	r.state = "settings";
	r.casts = get_property("crimbo26FreeCasts") == "true";
	r.enabled = get_property("crimbo26AutoBuy") == "true";
	r.skip = get_property("crimbo26SkipBlocked") == "true";
	r.perpile = max(0, pref_number("crimbo26MeatPerPile", 999999999));
	r.daily = max(0, pref_number("crimbo26MeatPerDay", 999999999));
	r.fallback = max(0, pref_number("crimbo26FallbackRes", 999));
	r.charged = pref_number("_crimbo26MallSpent", 999999999);
	return r;
}

void reply(shop_reply r, string state, string message) {
	r.state = state;
	r.message = message;
	write(to_json(r));
}

void save_settings() {
	string casts = form_field("casts");
	string enabled = form_field("enabled");
	string skip = form_field("skip");
	int per_pile = whole(form_field("perpile"), 999999999);
	int daily = whole(form_field("daily"), 999999999);
	int fallback = whole(form_field("fallback"), 999);
	if ((casts != "true" && casts != "false") || (enabled != "true" && enabled != "false") || (skip != "true" && skip != "false")
			|| per_pile < 0 || daily < 0 || fallback < 0
			|| (enabled == "true" && (per_pile == 0 || daily == 0))) {
		reply(settings(), "error", "Check the limits. Buying needs two positive Meat caps.");
		return;
	}
	set_property("crimbo26FreeCasts", casts);
	set_property("crimbo26AutoBuy", enabled);
	set_property("crimbo26SkipBlocked", skip);
	set_property("crimbo26MeatPerPile", per_pile);
	set_property("crimbo26MeatPerDay", daily);
	set_property("crimbo26FallbackRes", fallback);
	reply(settings(), "settings", "Saved");
}

record potion_plan {
	int cost;
	string ids;
};

// One dose per distinct effect. The short list excludes food, booze, spleen,
// equipment and random effects. Only price candidates relevant to this pile.
potion_plan plan_for(string modifier_name, int gap, int budget) {
	potion_plan [int] plans;
	plans[0] = new potion_plan(0, "");
	boolean [effect] seen;
	// Crimbo +9, short +9, +5, teas, powders and all-element potions.
	foreach id in $ints[12472,12470,12484,12488,12465,
			2432,2433,2434,2435,2436,10358,10351,10353,10356,10367,10910,
			8606,8607,8610,8608,8609,1439,1440,1441,1442,1443,
			9451,8976,12455,7664,6251,10785,11361] {
		item it = to_item(id);
		if (it == $item[none] || !is_tradeable(it) || !is_unrestricted(it)) continue;
		effect buff = effect_modifier(it, "Effect");
		if (buff == $effect[none] || seen[buff] || have_effect(buff) > 0) continue;
		int gain = numeric_modifier(buff, modifier_name).to_int();
		if (gain <= 0) continue;
		seen[buff] = true;
		int price = mall_price(it);
		if (price <= 0 || price > budget) continue;

		// Work backwards so this dose cannot appear twice in the same plan.
		for old from gap - 1 downto 0 {
			if (!(plans contains old)) continue;
			int next_level = min(gap, old + gain);
			int cost = plans[old].cost + price;
			if (cost > budget || ((plans contains next_level) && plans[next_level].cost <= cost)) continue;
			plans[next_level] = new potion_plan(cost, plans[old].ids + id + "@" + price + " ");
		}
	}
	if (plans contains gap) return plans[gap];
	return new potion_plan(0, "");
}

boolean busy_in_game() {
	return current_round() > 0 || in_multi_fight() || handling_choice() || choice_follows_fight();
}

// Mafia may retrieve a default casting implement even when you have a
// weaker one. Require a tool at or above its default already in hand.
boolean ready_tool(skill spell) {
	if (spell == $skill[Astral Shell]) {
		foreach id in $ints[9439,4317,2558,12069,60,7025] {
			if (item_amount(to_item(id)) + equipped_amount(to_item(id)) > 0) return true;
		}
	} else {
		foreach id in $ints[4319,6538,7027,2560,6042] {
			if (item_amount(to_item(id)) + equipped_amount(to_item(id)) > 0) return true;
		}
	}
	return false;
}

// Scarysauce can appear as both Scarysauce and Scariersauce. Casting the
// same skill again can add turns without raising resistance.
boolean buff_active(skill spell) {
	foreach i, buff in to_effects(spell) {
		if (have_effect(buff) > 0) return true;
	}
	return false;
}

boolean eligible(skill spell, effect buff, string mod_name) {
	if (!($skills[Elemental Saucesphere, Astral Shell, Scarysauce] contains spell)) return false;
	return have_skill(spell) && !buff_active(spell) && numeric_modifier(buff, mod_name) > 0
		&& mp_cost(spell) <= my_mp() && hp_cost(spell) == 0 && meat_cost(spell) == 0
		&& ready_tool(spell);
}

void boost(shop_reply r) {
	string kind = form_field("kind");
	int required = whole(form_field("required"), 999);
	if (kind != "hot" && kind != "cold" && kind != "spooky" && kind != "stench" && kind != "sleaze") {
		reply(r, "error", "Unknown element.");
		return;
	}
	if ((!r.enabled && !r.casts) || required < 0
			|| form_field("enabled") != r.enabled.to_string() || form_field("casts") != r.casts.to_string()
			|| (r.enabled && (r.perpile <= 0 || r.daily <= 0 || r.charged < 0))
			|| whole(form_field("daily"), 999999999) != r.daily
			|| whole(form_field("perpile"), 999999999) != r.perpile
			|| whole(form_field("fallback"), 999) != r.fallback) {
		reply(r, "error", "Buying disabled or settings changed. Reload the labyrinth.");
		return;
	}
	if (busy_in_game()) {
		reply(r, "error", "Finish the current choice or fight first.");
		return;
	}
	if (required == 0) required = r.fallback;
	string mod_name = kind + " Resistance";
	r.level = numeric_modifier(mod_name).to_int();
	if (r.level >= required || my_adventures() <= 0) {
		reply(r, "blocked", "No confirmed shortfall at " + r.level + " " + kind + ".");
		return;
	}
	string casts = "";
	if (r.casts) {
		boolean [skill] attempted;
		// Only inspect spell suggestions. Never execute a Maximizer command string.
		foreach i, suggestion in maximize(mod_name, 0, 0, 0, "cast") {
			// The Maximizer can refresh status before returning its list.
			r.level = numeric_modifier(mod_name).to_int();
			if (r.level >= required) break;
			skill spell = suggestion.skill;
			if (suggestion.score <= 0 || attempted[spell] || !eligible(spell, suggestion.effect, mod_name)) continue;
			if (busy_in_game()) {
				reply(r, "error", "Finish the current choice or fight first.");
				return;
			}
			attempted[spell] = true;
			int prior = r.level;
			boolean cast_ok = use_skill(1, spell);
			if (busy_in_game()) {
				reply(r, "error", "Check the current choice or fight after casting " + spell + ".");
				return;
			}
			r.level = numeric_modifier(mod_name).to_int();
			if (!cast_ok || r.level <= prior) {
				// Confirm a delayed or duration-only cast once, without recasting.
				if (!refresh_status()) {
					reply(r, "blocked", casts + "Could not refresh resistance after " + spell + ". No purchase made.");
					return;
				}
				r.level = numeric_modifier(mod_name).to_int();
				if (!buff_active(spell) && (!cast_ok || r.level <= prior)) {
					reply(r, "blocked", casts + spell + " unconfirmed. No purchase made. Check the gCLI.");
					return;
				}
			}
			casts += spell + (r.level <= prior ? " active (no gain) " : " ");
		}
		// Use the actual level, even if a suggestion assumed the stronger effect.
		r.level = numeric_modifier(mod_name).to_int();
		if (r.level >= required) {
			reply(r, "ready", casts + "→ " + kind + " " + r.level);
			return;
		}
	}
	int gap = required - r.level;
	int budget = min(r.perpile, r.daily - r.charged, my_meat());
	if (!r.enabled || gap <= 0 || gap > 100 || budget <= 0 || !can_interact() || my_adventures() <= 0) {
		reply(r, "blocked", casts + "No eligible purchase for " + kind + " at level " + r.level + ".");
		return;
	}
	potion_plan plan = plan_for(mod_name, gap, budget);
	if (plan.cost == 0) {
		reply(r, "blocked", casts + "No complete plan for " + required + " " + kind + " within " + budget + " Meat.");
		return;
	}

	string purchases = casts;
	foreach i, token in split_string(plan.ids, " ") {
		string [int] parts = split_string(token, "@");
		item it = to_item(parts[0].to_int());
		int price = parts[1].to_int();
		int before = my_meat();
		int stock = item_amount(it);
		effect buff = effect_modifier(it, "Effect");
		if (busy_in_game() || !can_interact() || have_effect(buff) > 0 || price <= 0
				|| price > min(budget, before) || r.charged + price > r.daily
				|| numeric_modifier(mod_name).to_int() != r.level) {
			reply(r, "error", "Conditions changed. Check inventory and resistance.");
			return;
		}

		// Reserve first, so a lost purchase response cannot free up the cap.
		set_property("_crimbo26MallSpent", r.charged + price);
		if (settings().charged != r.charged + price) {
			reply(r, "error", "Could not reserve the purchase against the daily cap.");
			return;
		}
		// The ASH buy() overload also considers NPCs. Restrict the CLI command
		// to player stores and use only the allowlisted ID and positive quote.
		boolean bought = cli_execute("buy from mall 1 ¶" + it.to_int() + "@" + price);
		int paid = before - my_meat();
		if (!bought || item_amount(it) != stock + 1 || paid < 1 || paid > price) {
			reply(settings(), "error", "Purchase unconfirmed. Check inventory and the gCLI before retrying.");
			return;
		}
		r.charged += paid;
		budget -= paid;
		set_property("_crimbo26MallSpent", r.charged);
		purchases += it + " (" + paid + " Meat) ";
		if (!use(1, it) || have_effect(buff) <= 0 || numeric_modifier(mod_name).to_int() <= r.level) {
			reply(r, "error", "Could not verify a resistance gain after buying " + purchases);
			return;
		}
		r.level = numeric_modifier(mod_name).to_int();
		if (r.level >= required) break;
	}
	reply(r, r.level >= required ? "ready" : "blocked", purchases + "→ " + kind + " " + r.level);
}

// Local counters only. A choice response can show the old form even
// though Mafia has already processed the item gain.
record pile_snapshot {
	string state;
	string gem;
	int quantity;
	int turns;
	int adventures;
};

void snapshot(string kind) {
	item gem = $item[none];
	switch (kind) {
		case "hot": gem = $item[Hell ruby]; break;
		case "cold": gem = $item[Hell sapphire]; break;
		case "stench": gem = $item[Hell emerald]; break;
		case "spooky": gem = $item[Hell hematite]; break;
		case "sleaze": gem = $item[Hell amethyst]; break;
	}
	if (gem == $item[none]) {
		reply(settings(), "error", "Cannot identify the pile's gem.");
		return;
	}
	write(to_json(new pile_snapshot("snapshot", gem.to_string(), item_amount(gem),
		turns_played(), my_adventures())));
}

void main() {
	if (my_hash() == "" || form_field("pwd") != my_hash()) {
		write("{}");
		return;
	}
	string op = form_field("op");
	if (op == "load") write(to_json(settings()));
	else if (op == "snapshot") snapshot(form_field("kind"));
	else if (op == "save") save_settings();
	else if (op == "boost") boost(settings());
	else reply(settings(), "error", "Unknown operation.");
}
