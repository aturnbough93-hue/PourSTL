(function (root, factory) {
  'use strict';
  if (typeof module === 'object' && module.exports) {
    module.exports = factory();
  } else {
    root.PourAgentTools = factory();
  }
})(globalThis, function () {
  'use strict';

  // Everything OmniAgent may do on /try. The Worker offers this list to the
  // model; bar-agent.js checks each call against it and runs it in the browser.
  // The server never runs a tool.
  const limits = {
    questionCharacters: 500,
    historyTurns: 6,
    historyCharacters: 600,
    nameCharacters: 80,
    names: { stocked: 150, shopping: 60, favorites: 40, own_recipes: 40 },
    barCharacters: 6000,
    rounds: 4,
    callsPerRound: 6,
    inputCharacters: 6000,
    resultCharacters: 2500,
    turnBytes: 32768,
    answerCharacters: 4000,
  };

  const text = (description, maxLength = 80) => ({ type: 'string', maxLength, description });
  const list = (description, maxItems = 20) => ({ type: 'array', items: { type: 'string', maxLength: 80 }, minItems: 1, maxItems, description });
  const choice = (options, description) => ({ type: 'string', enum: options, description });
  const whole = (minimum, maximum, description) => ({ type: 'integer', minimum, maximum, description });
  const tool = (description, properties = {}, required = []) => ({
    description, parameters: { type: 'object', properties, required, additionalProperties: false },
  });

  const tools = {
    find_drinks: tool(
      'Look up drinks in the visitor’s recipes. Use it before you name or recommend a drink, and to see what they can make. Flavor words rarely match, so search for an ingredient that gives the flavor (smoky: mezcal, bitter: Campari).',
      {
        search: text('Words from a drink name, ingredient, method or glass.'),
        with_ingredients: list('Every drink must use all of these.', 6),
        show: choice(['all', 'ready', 'almost', 'favorites', 'mine'],
          'ready: My Bar has everything. almost: one or two things missing. mine: the visitor’s own recipes.'),
      }),
    open_recipe: tool(
      'Show a recipe with exact measures. Use it for how to make a drink, and to change its servings or units.',
      {
        drink: text('Drink name. Leave out for the recipe that is already open.'),
        servings: whole(1, 24, 'Number of drinks.'),
        unit: choice(['oz', 'ml'], 'Unit for liquids.'),
      }),
    add_to_bar: tool(
      'Put bottles or ingredients the visitor has into My Bar.',
      { items: list('Names such as gin or lime juice.') }, ['items']),
    remove_from_bar: tool(
      'Take bottles or ingredients the visitor has run out of or no longer has out of My Bar.',
      { items: list('Names from My Bar.', 150) }, ['items']),
    add_to_shopping_list: tool(
      'Add to the shopping list: named items, everything a drink is missing, or both.',
      { items: list('Names of things to buy.'), missing_for: list('Drink names. Adds whatever My Bar lacks for each.', 6) }),
    remove_from_shopping_list: tool(
      'Take items off the shopping list without buying them.',
      { items: list('Names from the shopping list.', 60) }, ['items']),
    mark_bought: tool(
      'The visitor bought these: move them from the shopping list into My Bar.',
      { items: list('Names of things bought.', 60) }, ['items']),
    set_favorite: tool(
      'Add a drink to favorites or take it out.',
      { drink: text('Drink name.'), favorite: { type: 'boolean', description: 'true to add, false to remove.' } }, ['drink', 'favorite']),
    save_recipe: tool(
      'Save a recipe of the visitor’s own, such as one they describe or a variation. Open the original first if you need its measures. Amounts are for one drink.',
      {
        name: text('A new name, not the name of a built-in recipe.'),
        ingredients: {
          type: 'array', minItems: 1, maxItems: 20, description: 'One entry per ingredient.',
          items: {
            type: 'object', required: ['name', 'unit'], additionalProperties: false,
            properties: {
              name: text('Ingredient name.'),
              amount: { type: 'number', exclusiveMinimum: 0, maximum: 10000, description: 'Leave out only when the unit is top.' },
              unit: text('oz, ml, dash, barspoon, tsp, drop, twist, wedge, slice, leaf, sprig, cube, each, or top.', 20),
              optional: { type: 'boolean', description: 'true for a garnish or anything the drink works without.' },
              note: text('Short note.', 120),
            },
          },
        },
        instructions: text('How to make it.', 1500),
        glass: text('Glass.', 40),
        method: text('Stirred, Shaken, Built or similar.', 40),
        garnish: text('Garnish.', 100),
      }, ['name', 'ingredients', 'instructions']),
    delete_recipe: tool(
      'Delete one of the visitor’s own recipes. The page asks them to confirm.',
      { drink: text('Name of their own recipe.') }, ['drink']),
    find_stand_ins: tool(
      'Look up what can replace an ingredient and whether My Bar has it.',
      { ingredient: text('The missing ingredient.') }, ['ingredient']),
    start_timer: tool(
      'Start the prep timer, for example for stirring or infusing.',
      { seconds: whole(1, 3600, 'Length in seconds.') }, ['seconds']),
    stop_timer: tool('Stop the prep timer that is running.'),
    undo_last_change: tool('Undo the last change you made for the visitor.'),
  };

  // Small models send "4" for 4 or "gin" for ["gin"]. Tidy what is clear and
  // refuse the rest with a message the model can act on.
  function read(schema, value, label) {
    if (schema.type === 'array') {
      const values = typeof value === 'string' ? [value] : value;
      const problem = { error: label + ' must be a list of ' + schema.minItems + ' to ' + schema.maxItems + ' entries.' };
      if (!Array.isArray(values)) return problem;
      const cleaned = [];
      for (const entry of values) {
        if (typeof entry === 'string' && !entry.trim()) continue;
        const result = read(schema.items, entry, label);
        if (result.error) return { error: (typeof entry?.name === 'string' ? entry.name.trim().slice(0, 80) + ': ' : '') + result.error };
        cleaned.push(result.value);
      }
      return cleaned.length < schema.minItems || cleaned.length > schema.maxItems ? problem : { value: cleaned };
    }
    if (schema.type === 'object') {
      const source = value && typeof value === 'object' && !Array.isArray(value) ? value : {};
      const result = {};
      for (const [key, inner] of Object.entries(schema.properties)) {
        const given = Object.hasOwn(source, key) ? source[key] : undefined;
        const missing = given === undefined || given === null || (typeof given === 'string' && !given.trim());
        if (missing) {
          if (schema.required.includes(key)) return { error: key + ' is required.' };
          continue;
        }
        const entry = read(inner, given, key);
        if (entry.error) return entry;
        result[key] = entry.value;
      }
      return { value: result };
    }
    if (schema.type === 'boolean') {
      if (typeof value === 'boolean') return { value };
      return value === 'true' || value === 'false' ? { value: value === 'true' } : { error: label + ' must be true or false.' };
    }
    if (schema.type === 'integer' || schema.type === 'number') {
      const number = typeof value === 'string' && value.trim() ? Number(value) : value;
      const valid = typeof number === 'number' && Number.isFinite(number)
        && (schema.type === 'number' || Number.isInteger(number))
        && !(number < schema.minimum) && !(number <= schema.exclusiveMinimum) && number <= schema.maximum;
      if (valid) return { value: number };
      return { error: schema.type === 'integer'
        ? label + ' must be a whole number from ' + schema.minimum + ' to ' + schema.maximum + '.'
        : label + ' must be a number above 0.' };
    }
    if (typeof value !== 'string' || value.trim().length > schema.maxLength) {
      return { error: label + ' must be text of up to ' + (schema.maxLength || 40) + ' characters.' };
    }
    const cleaned = value.trim();
    if (!schema.enum) return { value: cleaned };
    const option = schema.enum.find(item => item === cleaned.toLowerCase());
    return option ? { value: option } : { error: label + ' must be one of: ' + schema.enum.join(', ') + '.' };
  }

  function check(name, input) {
    if (!Object.hasOwn(tools, name)) return { error: 'There is no such tool.' };
    return read(tools[name].parameters, input, name);
  }

  return { limits, tools, check };
});
