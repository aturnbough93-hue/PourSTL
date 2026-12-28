// The tool list is plain browser JavaScript so the page can load it as it is.
declare module "*/bar-agent-tools.js" {
  const Tools: {
    limits: {
      questionCharacters: number;
      historyTurns: number;
      historyCharacters: number;
      nameCharacters: number;
      names: {
        stocked: number;
        shopping: number;
        favorites: number;
        own_recipes: number;
      };
      barCharacters: number;
      rounds: number;
      callsPerRound: number;
      inputCharacters: number;
      resultCharacters: number;
      turnBytes: number;
      answerCharacters: number;
    };
    tools: Record<
      string,
      { description: string; parameters: Record<string, unknown> }
    >;
  };
  export default Tools;
}
