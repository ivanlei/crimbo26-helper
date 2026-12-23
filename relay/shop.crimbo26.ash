// shop.php?whichshop=crimbo26 relay override: how many of each of the Market
// Demon's wares you already own.
//
// A Demonic Store sells thirty things for six kinds of Hell gem, and a good
// half of them are the sort you buy once -- a tattoo, a Grimoire, one of the
// six sinners. So the question at every row is "have I got this already?", and
// the page answers it nowhere: a row is an icon, a name, a gem and a price. The
// obvious place to look is your inventory, but a thing bought to keep does not
// stay there -- it goes in the display case -- so neither half on its own is
// the answer. This file puts the sum of the two in brackets after the name, and
// only on the rows where it is not zero, so a row with nothing after it means
// you have none.
//
// THE FILENAME IS THE WHOLE TRICK, and it is worth knowing before you rename
// it. KoLmafia looks for an override for shop.php in two steps
// (KoLmafiaASH.getClientHTML): first relay/shop.<whichshop>.ash, then plain
// relay/shop.ash. So a file named for one shop decorates that shop and leaves
// every other one alone -- the general store, the armoury, the mall, the hermit
// -- instead of putting an ASH interpreter in front of all of them for the sake
// of thirty rows in one of them.
//
// The other side of that coin: the two are alternatives, not layers. If you
// already have a relay/shop.ash of your own, it will NOT run for this shop
// while this file is installed, and whatever it does to a shop page is lost
// here. That is a straight swap to make knowingly; the fix if you want both is
// to do this work inside your own shop.ash instead, guarded on
// form_field("whichshop").
//
// NO JAVASCRIPT AND NO STYLESHEET, unlike crimbo26.ash next door. The labyrinth
// page writes its own list from data it fetches separately, so an override is
// handed empty containers and has to put a script on the page to do anything at
// all. A shop page is the opposite: the names are in the HTML that arrives, so
// the count can be written into it on the way past and there is nothing to wait
// for. One file, dropped in relay/, is the whole install.
//
// SELF-CONTAINED, with no imports, for the same reason the rest of this
// repository is: a relay override resolves `import` against scripts/, so an
// override that imports is an override you cannot install by dropping one file
// in relay/.

// ------------------------------------------------------------- the helpers

// The opening of a shop row. KoL writes the ITEM ID into it -- <tr rel="12422">
// -- which is the one piece of identity on the row worth trusting. A name is
// not an identity in this game (several items share one, and an item with
// internal state can answer to more than one name), so resolving the printed
// text back through to_item() would be reading the least reliable part of the
// markup to find out what the most reliable part already says.
string C26_ROW = "<tr rel=\"";

// The name cell, as the game writes it:
//
//   <a onClick='javascript:descitem(706393484)'><b>torment jacks</b>&nbsp;...
//
// Matched on the description call and the <b> after it rather than on <b>
// alone, because the price cells on the same row are <b> too -- <b>1</b> for a
// Hell diamond -- and a pattern that could not tell them apart would be a
// pattern that counted the price.
string C26_NAME = "descitem\\(\\d+\\)'>\\s*<b>";

// The bracketed count, with the breakdown on hover.
//
// A non-breaking space rather than a plain one: the count belongs to the name
// it follows, and a narrow column is exactly where a browser would otherwise
// choose to break between them.
string c26Count(int inv, int disp) {
	string where;
	if (inv > 0 && disp > 0) {
		where = inv + " in inventory, " + disp + " in your display case";
	} else if (disp > 0) {
		where = disp + " in your display case";
	} else {
		where = inv + " in inventory";
	}
	return "<span class=\"c26own\" style=\"opacity:0.7\" title=\"" + where
		+ "\">&nbsp;(" + (inv + disp) + ")</span>";
}

// A run of digits and nothing else. to_int() on anything else answers zero
// rather than complaining, and item 0 is $item[none], so this is belt and
// braces -- but a silent zero in the middle of a page rewrite is the kind of
// thing that turns into "why is the first row annotated with somebody else's
// count", so the row is skipped outright instead.
boolean c26IsNumber(string text) {
	return create_matcher("^[0-9]{1,9}$", text).find();
}

// ---------------------------------------------------------------- the page

void main() {
	// No guard on the action. Every request this page makes comes back as the
	// page again -- buying is a POST to shop.php that answers with the shelf
	// you just bought from -- so the counts are wanted on all of them, and
	// after a purchase they are the point: the row you just bought says (1)
	// where a moment ago it said nothing.
	buffer page = visit_url();
	string whole = page.to_string();

	// REWRITTEN BY INDEX, NOT BY REPLACEMENT. The count differs on every row,
	// so replace_all cannot do it; append_replacement could, but the text being
	// spliced in around each match is the game's own HTML, and $ and \ are
	// meaningful in a Java replacement string. Copying the untouched stretches
	// across verbatim and appending at the insertion points has no such
	// question in it.
	buffer out;
	int copied = 0;

	matcher names = create_matcher(C26_NAME, whole);
	while (names.find()) {
		// The end of the name: the </b> that closes the <b> just matched. The
		// count goes directly after it, which is inside the anchor and before
		// the four &nbsp; the game pads the cell with -- so it reads as part of
		// the row's name instead of floating in the gap, and clicking it opens
		// the item description exactly as clicking the name does.
		int close = whole.index_of("</b>", names.end());
		if (close < 0) continue;

		// The row this name sits in, found backwards from the name rather than
		// forwards from the row, so a row the game wrote some other way is
		// simply a row with no count rather than a row that takes the next
		// one's.
		int row = whole.last_index_of(C26_ROW, names.start());
		if (row < 0) continue;
		int quote = whole.index_of("\"", row + C26_ROW.length());
		if (quote < 0) continue;

		// ...and it really is THIS name's row: a </tr> between the two means
		// the row ended before the name began, and the name belongs to
		// something else on the page entirely.
		int ended = whole.index_of("</tr>", quote);
		if (ended >= 0 && ended < names.start()) continue;

		string id = whole.substring(row + C26_ROW.length(), quote);
		if (!c26IsNumber(id)) continue;
		item it = id.to_int().to_item();
		if (it == $item[none]) continue;

		// WHAT GETS COUNTED, and why it is these two and nothing else.
		// item_amount is your inventory and display_amount is your display
		// case: between them they cover a thing you are carrying and a thing
		// you have put away to keep. The closet, Hagnk's and whatever is
		// equipped on a familiar are deliberately out of the sum -- each would
		// need its own word in the tooltip to be honest, and this is a shop
		// page, not an inventory report.
		//
		// display_amount asks KoLmafia for the display case's contents the
		// first time it is called and remembers them for the rest of the
		// session, and answers zero with no display case at all. So the cost is
		// one request, once, on the first load of this page in a session -- and
		// none at all on an account with no case to read.
		int inv = item_amount(it);
		int disp = display_amount(it);
		if (inv + disp <= 0) continue;

		out.append(whole.substring(copied, close + 4));
		out.append(c26Count(inv, disp));
		copied = close + 4;
	}
	out.append(whole.substring(copied, whole.length()));

	out.write();
}
