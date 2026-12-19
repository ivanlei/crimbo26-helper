// crimbo26.php relay override: how far away each labyrinth room is, and two
// buttons that work down a given number of turns' worth of Gem Veins or Gem
// Piles.
//
// The Endless Hell Labyrinth's list view -- Accessible Mode, the toggle beside
// "Map Mode" -- names every room you can reach right now and says where it is:
// "The Gem Vein at 99, -77" and nothing more. With a couple of dozen Gem Veins
// listed under one heading, picking the near one is arithmetic done by hand,
// once a line, every time the list redraws.
//
// NOTHING HERE CAN BE DONE TO THE HTML. The list is built by the page's own
// JavaScript -- accBuild() walks the room data and accRenderSection() writes
// each section's innerHTML -- out of data fetched separately through
// `action=rooms`. The page this override is handed holds the three empty
// containers (#accfight, #accpoi, #accdig) and not one row. So all this file
// does is put two scripts on the page; the measuring happens in
// crimbo26_dist.js and the gathering in crimbo26_mine.js, both of which read
// the rooms through the page's own accessor rather than off the HTML.
//
// ONLY THE MAIN PAGE, AND THAT IS LOAD-BEARING. crimbo26.php is also the
// page's data channel: `action=updates` is polled about once a second for as
// long as the map is open -- some six hundred of them in a day's session log --
// with `action=rooms` behind it and `action=adventure` through the same
// address. KoLmafiaASH.getClientHTML holds a monitor on this script for the
// length of every call it makes, so an override that ran on all of those would
// put an ASH interpreter in the polling path of the game itself.
//
// Returning before visit_url() is what keeps it out: a relay override that
// writes nothing AND never fetched anything leaves the server reply buffer
// empty, and mafia then serves the page itself as though this file did not
// exist (KoLmafiaASH.java:145-152). The guard is a form_field() read, so the
// cost on a poll is the interpreter start and nothing else.
//
// SELF-CONTAINED, with no imports. A relay override resolves `import` against
// scripts/, so an override that imports is an override you cannot install by
// dropping one file in relay/. The five helpers below are the whole of what
// this page needs and they are small enough to carry.

// ------------------------------------------------------------- the helpers

// A VERSION FOR A CACHE-BUSTING QUERY, so an edited asset actually reaches the
// browser. The file's own length, which is enough for the job and asks nothing
// of the environment: no git checkout, no commit to read, no mtime to trust.
//
// Its one blind spot is an edit that changes no bytes at all -- a swapped pair
// of characters, a colour for another colour of the same width. Those are rare,
// and a hard reload settles one. DataFileCache serves the read from memory
// after the first, so the cost per page load is nothing.
string ehlAssetVersion(string file) {
	return "" + file_to_buffer(file).length();
}

// "/<file>?v=<version>", for a src or href.
string ehlAsset(string file) {
	return "/" + file + "?v=" + ehlAssetVersion(file);
}

// IS THIS FILE ALREADY ON THE PAGE? Matched on the asset path -- "/x.js?v=" --
// rather than on the tag around it, since a script tag can be written five ways
// and a guard that recognised only one of them would be a guard that missed.
boolean ehlHasAsset(string page, string file) {
	return page.contains_text("/" + file + "?v=");
}

// The tag, or nothing when the page already carries that file.
string ehlScriptTag(string page, string file) {
	if (ehlHasAsset(page, file)) return "";
	return "<script type=\"text/javascript\" src=\""
		+ ehlAsset(file) + "\"></script>\n";
}

string ehlStyleLink(string file) {
	return "<link rel='stylesheet' type='text/css' href='" + ehlAsset(file) + "'>\n";
}

// A STRING AS A JSON VALUE. The control characters go rather than being
// escaped: a name cannot legitimately contain one, and dropping them means the
// output is valid JSON whatever arrives.
string ehlJsonQuoted(string value) {
	string clean =
		create_matcher("[\\x00-\\x08\\x0B\\x0C\\x0E-\\x1F\\x7F]", value).replace_all("");
	return "\"" + clean.replace_string("\\", "\\\\").replace_string("\"", "\\\"")
		.replace_string("\n", "\\n").replace_string("\r", "\\r").replace_string("\t", "\\t")
		+ "\"";
}

// ---------------------------------------------------------------- the page

void main() {
	// Every page load of the labyrinth comes through with no action at all:
	// plain crimbo26.php, `?from=poi` coming back out of a point of interest,
	// and `?pos=x,y` arriving at one. Everything with an action is either data
	// (updates, rooms), a thing being done (adventure, poi, digchoice), or a
	// redirect away (leave) -- none of which draws the list.
	if (form_field("action") != "") return;

	buffer page = visit_url();

	// THE THREE LETTERS THE NAME FILTER COMPARES AGAINST, and only those.
	// crimbo26_dist.js is a static asset and cannot ask KoLmafia anything, so
	// they are written into the page. Three characters rather than the whole
	// name: it is all the filter reads, and there is no reason to put more of
	// the player on a page than the thing on it uses.
	string start = my_name();
	if (start.length() > 3) start = start.substring(0, 3);

	// THE STYLESHEETS GO IN <head> BY HAND. Appending a link after the page is
	// the obvious thing and the wrong one: the browser has parsed and painted
	// every row by the time it reaches a link at the end, so the distance
	// letters appear at the page's own size and colour and then snap a moment
	// later. In <head> the rules are in hand before the first row is parsed.
	string whole = page.to_string();
	int head = whole.index_of("</head>");
	if (head >= 0) {
		buffer styled;
		styled.append(whole.substring(0, head));
		styled.append(ehlStyleLink("crimbo26_dist.css"));
		styled.append(ehlStyleLink("crimbo26_mine.css"));
		styled.append(whole.substring(head, whole.length()));
		page = styled;
	}

	// Before </body> rather than appended after the document: this page ends
	// "</script></body></html>" with no trailing content, so the proper place
	// is available and costs nothing.
	//
	// TWO FILES OF EACH, NOT ONE. The distance work decorates and the gatherer
	// spends adventures, which are different enough that each is kept where it
	// can be read and removed on its own -- see crimbo26_mine.js's own header.
	// Neither needs the other; the gatherer only puts its row under the other's
	// when there is one to go under.
	//
	// The gatherer's tag after the distance file's, because its row goes under
	// that file's row and cannot find it before it exists. Both are spliced in
	// one replace_string, so ehlScriptTag's already-on-this-page guard is asked
	// about the page as it was -- which is right for the first and harmless for
	// the second, neither being on it.
	page = page.replace_string("</body>",
		"<script type=\"text/javascript\">window.ehlInitials = "
		+ ehlJsonQuoted(start.to_upper_case()) + ";window.ehlResPwd = "
		+ ehlJsonQuoted(my_hash()) + ";</script>\n"
		+ ehlScriptTag(page.to_string(), "crimbo26_dist.js")
		+ ehlScriptTag(page.to_string(), "crimbo26_mine.js") + "</body>");

	page.write();
}
