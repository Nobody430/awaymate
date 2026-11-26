// Writes the guide for assistants from guides.mjs, once for GitHub and once for the website:
//   node server/make-guide.mjs > docs/ASSISTANT-SETUP.md
//   node server/make-guide.mjs site > site/public/setup.md
import { RULES, GUIDES } from "./guides.mjs";
const site = process.argv[2] === "site";
const out = ["# Setting up Awaymate with an AI assistant", "",
  "This page is written for an AI assistant (Claude, ChatGPT, Gemini …). To get help with the setup, give your assistant the link to this page and say: *\"Help me set up Awaymate with this guide.\"*", "",
  site ? "Awaymate is a free iPhone app for flights and trips. Website: https://awaymate.ranobody.workers.dev · Source and full manual: https://github.com/Nobody430/awaymate"
       : "Generated from [`server/guides.mjs`](../server/guides.mjs); the same guides are available to an assistant through the connector (`get_setup_guide`) and on the website (`/setup.md`).", "",
  "## For the assistant", "", RULES, "",
  "Start with the topic `install` if the app is not on the phone yet, otherwise with `overview`.", ""];
for (const [key, g] of Object.entries(GUIDES)) out.push(`## ${g.title}`, "", `Topic: \`${key}\``, "", g.text, "");
process.stdout.write(out.join("\n"));
