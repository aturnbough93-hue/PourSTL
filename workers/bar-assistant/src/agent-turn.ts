import type { ModelMessage } from "ai";
import Tools from "../../../website/bar-agent-tools.js";

// One request from the page: the question, recent conversation, the names in
// the visitor's bar, and the tool results so far. Everything here comes from a
// browser, so it is checked in full and only ever treated as information.
const { limits } = Tools;
type JsonObject = Record<string, unknown>;
type Call = { name: string; input: JsonObject; result: JsonObject };
export type AgentTurn = {
  question: string;
  history: { from: "visitor" | "omniagent"; text: string }[];
  bar: JsonObject;
  rounds: Call[][];
};

const lists = Object.entries(limits.names);
const hidden = lists.map(([key]) => `${key}_not_shown`);
const counts: Record<string, [number, number]> = {
  servings: [1, 24],
  timer_seconds: [0, 3600],
  can_make: [0, 100_000],
  recipes: [0, 100_000],
};
const controls = /[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/u;
const lineControls = /[\u0000-\u001f\u007f]/u;

function record(value: unknown): value is JsonObject {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}
const exact = (value: unknown, keys: string[]): value is JsonObject =>
  record(value) &&
  Object.keys(value).length === keys.length &&
  keys.every((key) => Object.hasOwn(value, key));
const text = (value: unknown, max: number): value is string =>
  typeof value === "string" &&
  value.trim() !== "" &&
  value.length <= max &&
  !controls.test(value);
const name = (value: unknown): value is string =>
  text(value, limits.nameCharacters) && !lineControls.test(value);
const within = (value: unknown, [min, max]: [number, number]) =>
  Number.isSafeInteger(value) &&
  (value as number) >= min &&
  (value as number) <= max;

function validBar(value: unknown): value is JsonObject {
  if (!record(value) || JSON.stringify(value).length > limits.barCharacters)
    return false;
  const { open_recipe: open, unit, ...rest } = value;
  if (!name(open) || (unit !== "oz" && unit !== "ml")) return false;
  for (const [key, max] of lists) {
    const names = rest[key];
    if (!Array.isArray(names) || names.length > max || !names.every(name))
      return false;
  }
  if (!Object.entries(counts).every(([key, range]) => within(rest[key], range)))
    return false;
  const known = [...lists.map(([key]) => key), ...Object.keys(counts)];
  return Object.keys(rest).every(
    (key) =>
      known.includes(key) ||
      (hidden.includes(key) && within(rest[key], [1, 100_000])),
  );
}

const validCall = (value: unknown): value is Call =>
  exact(value, ["name", "input", "result"]) &&
  typeof value.name === "string" &&
  Object.hasOwn(Tools.tools, value.name) &&
  record(value.input) &&
  JSON.stringify(value.input).length <= limits.inputCharacters &&
  record(value.result) &&
  JSON.stringify(value.result).length <= limits.resultCharacters;

export function parseAgentTurn(value: unknown): AgentTurn | null {
  if (!exact(value, ["question", "history", "bar", "rounds"])) return null;
  const { question, history, bar, rounds } = value;
  if (
    !text(question, limits.questionCharacters) ||
    !validBar(bar) ||
    !Array.isArray(history) ||
    history.length > limits.historyTurns ||
    history.length % 2 !== 0 ||
    !history.every(
      (entry, index) =>
        exact(entry, ["from", "text"]) &&
        entry.from === (index % 2 ? "omniagent" : "visitor") &&
        text(entry.text, limits.historyCharacters),
    ) ||
    !Array.isArray(rounds) ||
    rounds.length > limits.rounds ||
    !rounds.every(
      (round) =>
        Array.isArray(round) &&
        round.length >= 1 &&
        round.length <= limits.callsPerRound &&
        round.every(validCall),
    )
  )
    return null;
  return { question: question.trim(), history, bar, rounds } as AgentTurn;
}

function describeBar(bar: JsonObject) {
  const names = (label: string, key: string) => {
    const shown = bar[key] as string[];
    const more = bar[`${key}_not_shown`];
    return `${label}: ${shown.join(", ") || "nothing"}${more ? `, and ${more} more` : ""}`;
  };
  return [
    names("In My Bar", "stocked"),
    names("Shopping list", "shopping"),
    names("Favorites", "favorites"),
    names("Their own recipes", "own_recipes"),
    `Open recipe: ${bar.open_recipe}, ${bar.servings} ${bar.servings === 1 ? "serving" : "servings"}, ${bar.unit}`,
    `Prep timer: ${bar.timer_seconds ? `${bar.timer_seconds} seconds left` : "off"}`,
    `They can make ${bar.can_make} of ${bar.recipes} recipes now.`,
  ].join("\n");
}

export function agentMessages(turn: AgentTurn): ModelMessage[] {
  return [
    ...turn.history.map(({ from, text: content }): ModelMessage => ({
      role: from === "visitor" ? "user" : "assistant",
      content,
    })),
    {
      role: "user",
      content: `<my_bar>\n${describeBar(turn.bar)}\n</my_bar>\n\n${turn.question}`,
    },
    ...turn.rounds.flatMap((round, step): ModelMessage[] => {
      const calls = round.map((call, index) => ({
        ...call,
        toolCallId: `call_${step + 1}_${index + 1}`,
      }));
      return [
        {
          role: "assistant",
          content: calls.map(({ toolCallId, name: toolName, input }) => ({
            type: "tool-call",
            toolCallId,
            toolName,
            input,
          })),
        },
        {
          role: "tool",
          content: calls.map(({ toolCallId, name: toolName, result }) => ({
            type: "tool-result",
            toolCallId,
            toolName,
            output: { type: "json", value: result as never },
          })),
        },
      ];
    }),
  ];
}
