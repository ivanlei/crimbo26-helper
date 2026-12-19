// Called only by the gear button. Keep maximization off the map polling path.
void main() {
	if (my_hash() == "" || form_field("pwd") != my_hash()) {
		write("Reload the labyrinth to refresh your session.");
		return;
	}

	// Never accept an arbitrary Maximizer expression from the page.
	string target = form_field("target");
	if (target != "hot" && target != "cold" && target != "spooky"
			&& target != "stench" && target != "sleaze" && target != "elemental") {
		write("Choose a supported element.");
		return;
	}
	if (current_round() > 0 || in_multi_fight() || handling_choice()) {
		write("Finish the current fight or choice before changing equipment.");
		return;
	}

	if (!maximize(target + " resistance", false)) {
		write("Maximizer failed. Check your equipment and the gCLI.");
		return;
	}
	write("OK Hot " + numeric_modifier("Hot Resistance").to_int()
		+ ", Cold " + numeric_modifier("Cold Resistance").to_int()
		+ ", Spooky " + numeric_modifier("Spooky Resistance").to_int()
		+ ", Stench " + numeric_modifier("Stench Resistance").to_int()
		+ ", Sleaze " + numeric_modifier("Sleaze Resistance").to_int());
}
