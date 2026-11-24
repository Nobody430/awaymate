// Writes docs/ASSISTANT-SETUP.md from guides.mjs:  node server/make-guide.mjs > docs/ASSISTANT-SETUP.md
import { RULES, GUIDES } from "./guides.mjs";
const out = ["# Setting up Awaymate with an AI assistant", "",
  "This page is written for an AI assistant (Claude, ChatGPT …). To get help with the setup, give your assistant the link to this page and say: *\"Help me set up Awaymate with this guide.\"*", "",
  "Generated from [`server/guides.mjs`](../server/guides.mjs); the same guides are available to an assistant through the connector (`get_setup_guide`).", "",
  "## For the assistant", "", RULES, ""];
for (const [key, g] of Object.entries(GUIDES)) out.push(`## ${g.title}`, "", `Topic: \`${key}\``, "", g.text, "");
process.stdout.write(out.join("\n"));
