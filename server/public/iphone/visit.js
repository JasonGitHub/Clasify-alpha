// PostHog `site_visit` for the iPhone page, as the Mac page sends it (../launch-page/wire.js): this
// page ran its script, with this visit's short-link key (?from=). Nothing else is sent or counted here.
import { apiBase, sendSiteEvent, takeFrom, visitPath } from "../beta-page/logic.js";

const { from } = takeFrom(location, history, () => localStorage, Date.now());
sendSiteEvent(apiBase(location.hostname) + visitPath, { page: "iphone", link: from });
