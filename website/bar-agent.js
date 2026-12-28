(function (root, factory) {
  'use strict';
  if (typeof module === 'object' && module.exports) {
    module.exports = factory(require('./demo-core.js'), require('./bar-assistant.js'), require('./bar-agent-tools.js'));
  } else {
    root.PourBarAgent = factory(root.PourWeb, root.PourAssistant, root.PourAgentTools);
  }
})(globalThis, function (App, Assistant, Tools) {
  'use strict';

  // OmniAgent's hands. The online model only chooses tools; this file checks
  // each choice and applies it to the visitor's own bar in this browser. The
  // page supplies the bar, the timer, the network call and the screen (host).
  const { limits } = Tools;
  const listedDrinks = 8;
  const removalsWithoutAsking = 3;

  const words = value => App.normalize(value).replace(/['’]/g, '').split(/[^\p{L}\p{N}]+/u).filter(Boolean);
  const phrase = value => ' ' + words(value).join(' ') + ' ';
  const capitalized = value => value.charAt(0).toUpperCase() + value.slice(1);
  const allRecipes = state => [...App.recipes, ...state.customRecipes];
  const nameOf = (id, state) => App.ingredientName(id, state);

  function joined(names) {
    const shown = names.length > 4 ? [...names.slice(0, 3), (names.length - 3) + ' more'] : names;
    return shown.length < 2 ? shown.join('') : shown.slice(0, -1).join(', ') + ' and ' + shown.at(-1);
  }

  // The visitor's own wording, unless it is only a different spelling of the name.
  function label(raw, state) {
    const known = nameOf(App.ingredientID(raw), state);
    return phrase(known) === phrase(raw) ? known : capitalized(raw);
  }

  function shortened(text, length) {
    return text.length <= length ? text : text.slice(0, length - 1).trimEnd() + '…';
  }

  function plainText(value) {
    return value
      .replace(/<think>[\s\S]*?<\/think>/gi, '')
      .replace(/[\u0000-\u0008\u000b-\u001f\u007f\u202a-\u202e\u2066-\u2069]/g, '')
      .replace(/\[([^\]\n]+)\]\([^)\s]*\)/g, '$1')
      .replace(/^\s{0,3}#{1,6}\s+/gm, '')
      .replace(/^(\s*)[-*+]\s+/gm, '$1• ')
      .replace(/(\*\*|__)(?=\S)([\s\S]*?\S)\1/g, '$2')
      .replace(/(^|[^\w*])\*(?=\S)([^*\n]*\S)\*(?!\w)/g, '$1$2')
      .replace(/`+([^`\n]+)`+/g, '$1')
      .replace(/[ \t]+$/gm, '').replace(/\n{3,}/g, '\n\n').trim();
  }

  // Keep every tool result inside its limit by halving its longest part.
  function fit(result) {
    while (JSON.stringify(result).length > limits.resultCharacters) {
      const [key, value] = Object.entries(result)
        .filter(([, part]) => (Array.isArray(part) && part.length > 1) || (typeof part === 'string' && part.length > 40))
        .sort((a, b) => JSON.stringify(b[1]).length - JSON.stringify(a[1]).length)[0] || [];
      if (!key) return { error: 'The result was too long to show.' };
      const half = Math.ceil(value.length / 2);
      result = { ...result, [key]: typeof value === 'string' ? shortened(value, half) : value.slice(0, half), shortened: true };
    }
    return result;
  }

  function fitTurn(turn) {
    const size = () => new TextEncoder().encode(JSON.stringify(turn)).length;
    for (const call of turn.rounds.flat()) {
      if (size() <= limits.turnBytes) break;
      call.result = { shortened: true };
      if (JSON.stringify(call.input).length > 200) call.input = {};
    }
    return turn;
  }

  const makeable = state => allRecipes(state).filter(recipe => App.matchRecipe(recipe, state.inventory).canMake);

  function describeBar(state, timerSeconds) {
    const recipes = allRecipes(state);
    const open = App.resolveRecipe(state.selected, state.customRecipes);
    const lists = {
      stocked: state.inventory.map(id => nameOf(id, state)),
      shopping: state.shopping.map(id => nameOf(id, state)),
      favorites: recipes.filter(recipe => state.favorites.includes(recipe.id)).map(recipe => recipe.name),
      own_recipes: state.customRecipes.map(recipe => recipe.name),
    };
    const oneLine = name => name.replace(/[\u0000-\u001f\u007f]+/g, ' ');
    const shown = Object.fromEntries(Object.entries(lists).map(([key, names]) => [key, names.slice(0, limits.names[key]).map(oneLine)]));
    const bar = () => ({
      ...shown,
      ...Object.fromEntries(Object.entries(lists).filter(([key, names]) => names.length > shown[key].length)
        .map(([key, names]) => [key + '_not_shown', names.length - shown[key].length])),
      open_recipe: oneLine(open.name), servings: state.servings, unit: state.unit, timer_seconds: timerSeconds,
      can_make: makeable(state).length, recipes: recipes.length,
    });
    while (JSON.stringify(bar()).length > limits.barCharacters) {
      const [longest] = Object.keys(shown).sort((a, b) => JSON.stringify(shown[b]).length - JSON.stringify(shown[a]).length);
      shown[longest] = shown[longest].slice(0, -Math.ceil(shown[longest].length / 10));
    }
    return bar();
  }

  // "Whiskey", "rum" and "vermouth" mean the whole family when someone is
  // looking for a drink, even though recipes ask for one member of it.
  function ingredientTest(name) {
    const [word, ...rest] = words(name);
    if (!rest.length && /^rums?$/.test(word)) return id => /(?:^|-)rum$/.test(id);
    if (!rest.length && /^whisk(?:e?ys?|ies)$/.test(word)) return id => /whiske?y$|^bourbon$|^scotch$/.test(id);
    if (!rest.length && /^vermouths?$/.test(word)) return id => /vermouth$/.test(id);
    const wanted = App.ingredientID(name);
    return id => id === wanted;
  }

  const filler = new Set(('a an and any anything are as at can cocktail cocktails do drink drinks for from good have i in is it like make me '
    + 'my nice of on one or people please recipe recipes some something that the their them this to two three four five six eight ten '
    + 'tonight use uses using want what with you').split(' '));

  function findDrinks(input, state) {
    const show = input.show || 'all';
    const uses = (recipe, test) => recipe.ingredients.some(line => test(line.id));
    let found = allRecipes(state)
      .map(recipe => ({ recipe, missing: App.matchRecipe(recipe, state.inventory).missing, score: 0, nameHits: 0, extraWords: 0 }))
      .filter(({ recipe, missing }) => show === 'all'
        || (show === 'ready' && !missing.length)
        || (show === 'almost' && missing.length >= 1 && missing.length <= 2)
        || (show === 'favorites' && state.favorites.includes(recipe.id))
        || (show === 'mine' && state.customRecipes.includes(recipe)));
    for (const name of input.with_ingredients || []) {
      const test = ingredientTest(name);
      found = found.filter(({ recipe }) => uses(recipe, test));
    }
    let note;
    const terms = words(input.search || '').filter(word => !filler.has(word));
    if (terms.length) {
      const test = ingredientTest(terms.join(' '));
      const anywhere = allRecipes(state).some(recipe => uses(recipe, test));
      if (anywhere) {
        found = found.filter(({ recipe }) => uses(recipe, test));
      } else {
        const has = (tokens, term) => tokens.has(term) || (term.length > 3 && (tokens.has(term.replace(/e?s$/, ''))
          || tokens.has(term.replace(/s$/, '')) || [...tokens].some(token => token.startsWith(term))));
        for (const entry of found) {
          const { recipe } = entry;
          const name = new Set(words(recipe.name));
          const rest = new Set(words([recipe.method, recipe.glass, ...recipe.tags, ...recipe.ingredients.map(line => line.name)].join(' ')));
          entry.nameHits = terms.filter(term => has(name, term)).length;
          entry.extraWords = entry.nameHits ? name.size - entry.nameHits : 0;
          entry.score = terms.filter(term => has(name, term) || has(rest, term)).length;
        }
        const best = Math.max(0, ...found.map(entry => entry.score));
        found = found.filter(entry => best > 0 && entry.score === best);
        if (best && best < terms.length) note = 'Nothing matches all of that. These match part of it.';
      }
    }
    const favorite = ({ recipe }) => state.favorites.includes(recipe.id);
    found.sort((a, b) => b.nameHits - a.nameHits || a.extraWords - b.extraWords || a.missing.length - b.missing.length
      || Number(favorite(b)) - Number(favorite(a)) || a.recipe.name.localeCompare(b.recipe.name));
    if (!found.length) note = 'Nothing matches. Try fewer words, one ingredient, or show "almost".';
    return {
      total: found.length,
      drinks: found.slice(0, listedDrinks).map(entry => ({
        name: entry.recipe.name, ready: !entry.missing.length,
        ...(entry.missing.length ? { missing: entry.missing.map(line => nameOf(line.id, state)) } : {}),
        uses: entry.recipe.ingredients.slice(0, 8).map(line => line.name),
        ...(favorite(entry) ? { favorite: true } : {}),
      })),
      ...(note ? { note } : {}),
    };
  }

  function findRecipe(name, recipes) {
    const found = Assistant.findRecipe(name, recipes);
    if (found.kind === 'one') return { recipe: found.recipe };
    if (found.kind === 'none') return { error: 'No recipe called ' + name + '. Use find_drinks to look for it.' };
    return { error: 'More than one recipe matches ' + name + '. Ask the visitor which one.', choices: found.recipes.slice(0, listedDrinks).map(recipe => recipe.name) };
  }

  function recipeCard(recipe, state) {
    const listed = /Detailed mixing sequence.*not included/.test(recipe.instructions);
    return {
      type: 'recipe', title: recipe.name, servings: state.servings,
      measures: recipe.ingredients.map(line => App.formatMeasure(line.amount, line.unit, state.servings, state.unit) + ' ' + line.name
        + (line.optional ? ' (optional)' : '') + (line.note ? ' — ' + line.note : '')),
      details: [recipe.method, recipe.glass].filter(Boolean).join(' · '), garnish: recipe.garnish || '',
      steps: listed ? '' : recipe.instructions,
      missing: App.matchRecipe(recipe, state.inventory).missing.map(line => nameOf(line.id, state)),
    };
  }

  const unitWords = new Map(Object.entries({
    ounce: 'oz', ounces: 'oz', milliliter: 'ml', milliliters: 'ml', millilitre: 'ml', millilitres: 'ml', dashes: 'dash', drops: 'drop',
    barspoons: 'barspoon', teaspoon: 'tsp', teaspoons: 'tsp', leaves: 'leaf', twists: 'twist', wedges: 'wedge', slices: 'slice',
    sprigs: 'sprig', cubes: 'cube', splashes: 'splash', pinches: 'pinch', wheels: 'wheel', pieces: 'piece', parts: 'part',
    whole: 'each', count: 'each', top: 'topUp', 'to top': 'topUp', 'top up': 'topUp', topup: 'topUp',
  }));
  const convertedUnits = { cl: ['ml', 10], tbsp: ['oz', 0.5], tablespoon: ['oz', 0.5], tablespoons: ['oz', 0.5], cup: ['oz', 8], cups: ['oz', 8] };

  function readLine(line) {
    const word = App.normalize(line.unit);
    const [unit, factor] = Object.hasOwn(convertedUnits, word) ? convertedUnits[word] : [unitWords.get(word) || word, 1];
    if (!App.units.includes(unit)) return { error: 'The unit ' + line.unit + ' for ' + line.name + ' is not one PourSTL uses.' };
    if (unit !== 'topUp' && !line.amount) return { error: 'An amount for ' + line.name + ' is required.' };
    return { value: { ...line, unit, amount: unit === 'topUp' ? 0 : line.amount * factor } };
  }

  // Put items back where they were without disturbing anything changed since.
  function putBack(current, before, returned) {
    const kept = before.filter(id => current.includes(id) || returned.includes(id));
    return [...kept, ...current.filter(id => !kept.includes(id))];
  }

  function forgetNames(state, names) {
    const used = new Set([...state.inventory, ...state.shopping]);
    return { ...state, ingredientNames: state.ingredientNames.filter(name => !names.includes(name) || used.has(App.ingredientID(name))) };
  }

  const claim = /\b(?:I|we)(?:'ve| have)?(?: just| also| now)? (?:added|removed|saved|deleted|moved|marked|put|set|started|stopped|updated|replaced|cleared|opened|undone|undid)\b|^(?:done|added|removed|saved|deleted|updated|cleared)\b/i;

  const working = {
    find_drinks: 'Looking through the recipes…', open_recipe: 'Opening the recipe…', find_stand_ins: 'Checking stand-ins…',
    add_to_bar: 'Updating My Bar…', remove_from_bar: 'Updating My Bar…', mark_bought: 'Updating My Bar…',
    add_to_shopping_list: 'Updating your shopping list…', remove_from_shopping_list: 'Updating your shopping list…',
    save_recipe: 'Saving the recipe…',
  };

  function createAgent(host) {
    const history = [];
    const changes = [];
    const namedDrinks = new Set();

    // Apply a change, show it, and remember how to reverse only that change.
    function apply(text, next, revert) {
      const before = host.getState();
      const checked = App.validateState(next);
      const newNames = checked.ingredientNames.filter(name => !before.ingredientNames.includes(name));
      host.setState(checked);
      const item = {
        type: 'change', text, undone: false,
        undo() {
          if (item.undone) return false;
          item.undone = true;
          const reverted = App.validateState({ ...host.getState(), ...revert(host.getState()) });
          host.setState(App.validateState(forgetNames(reverted, newNames)));
          item.onUndo?.();
          return true;
        },
      };
      changes.push(item);
      host.show(item);
    }

    function progress(before) {
      const had = new Set(makeable(before).map(recipe => recipe.id));
      const now = makeable(host.getState());
      const gained = now.filter(recipe => !had.has(recipe.id)).map(recipe => recipe.name);
      return { can_make: now.length, ...(gained.length ? { new_drinks: gained.slice(0, listedDrinks), new_drinks_total: gained.length } : {}) };
    }

    // Names as the visitor gave them, matched to bottles, each bottle once.
    function bottles(items, state) {
      const seen = new Map();
      for (const raw of items) {
        const id = App.ingredientID(raw);
        if (id && !seen.has(id)) seen.set(id, raw);
      }
      return [...seen].map(([id, raw]) => ({ id, raw, label: label(raw, state) }));
    }

    async function agreed(text, yes, signal) {
      return await host.confirm({ text, yes }, signal) === true && !signal.aborted;
    }
    const refused = { error: 'The visitor said no, so nothing was changed.' };

    const run = {
      find_drinks: input => findDrinks(input, host.getState()),

      open_recipe(input) {
        const state = host.getState();
        const found = input.drink ? findRecipe(input.drink, allRecipes(state)) : { recipe: App.resolveRecipe(state.selected, state.customRecipes) };
        if (found.error) return found;
        const next = App.validateState({ ...state, selected: found.recipe.id, servings: input.servings || state.servings, unit: input.unit || state.unit });
        host.setState(next);
        const card = recipeCard(found.recipe, next);
        host.show(card);
        return {
          drink: card.title, servings: card.servings, measures: card.measures, details: card.details,
          ...(card.garnish ? { garnish: card.garnish } : {}),
          ...(card.steps ? { steps: card.steps } : { note: 'PourSTL has no mixing steps for this one. Give the usual technique for its method and say it is general advice.' }),
          ready: !card.missing.length, ...(card.missing.length ? { missing: card.missing } : {}),
        };
      },

      add_to_bar({ items }) {
        const before = host.getState();
        const wanted = bottles(items, before);
        const added = wanted.filter(({ id }) => !before.inventory.includes(id));
        const present = wanted.filter(({ id }) => before.inventory.includes(id)).map(({ id }) => nameOf(id, before));
        if (!added.length) return { added: [], already_there: present, can_make: makeable(before).length };
        const next = added.reduce((state, { raw }) => App.addIngredient(state, raw, 'inventory'), before);
        const ids = added.map(({ id }) => id);
        const renamed = added.filter(entry => entry.label !== nameOf(entry.id, next));
        apply('Added ' + joined(added.map(entry => nameOf(entry.id, next) + (renamed.includes(entry) ? ' (' + entry.label + ')' : ''))) + ' to My Bar', next,
          state => ({ inventory: state.inventory.filter(id => !ids.includes(id)) }));
        const recipes = allRecipes(next);
        const unused = added.filter(({ id }) => !recipes.some(recipe => recipe.ingredients.some(line => line.id === id)));
        const listed = ids.filter(id => next.shopping.includes(id)).map(id => nameOf(id, next));
        return {
          added: ids.map(id => nameOf(id, next)), ...(present.length ? { already_there: present } : {}),
          ...(renamed.length ? { counted_as: Object.fromEntries(renamed.map(entry => [entry.label, nameOf(entry.id, next)])) } : {}),
          ...(unused.length ? { not_in_any_recipe: unused.map(({ id }) => nameOf(id, next)) } : {}),
          ...(listed.length ? { still_on_shopping_list: listed } : {}), ...progress(before),
        };
      },

      async remove_from_bar({ items }, signal) {
        const before = host.getState();
        const wanted = bottles(items, before);
        const removed = wanted.filter(({ id }) => before.inventory.includes(id)).map(({ id }) => id);
        const absent = wanted.filter(({ id }) => !before.inventory.includes(id)).map(entry => entry.label);
        if (removed.length > removalsWithoutAsking && !await agreed('Remove ' + removed.length + ' items from My Bar?', 'Remove', signal)) return refused;
        const names = removed.map(id => nameOf(id, before));
        if (names.length) {
          const now = host.getState();
          apply('Removed ' + joined(names) + ' from My Bar', { ...now, inventory: now.inventory.filter(id => !removed.includes(id)) },
            state => ({ inventory: putBack(state.inventory, before.inventory, removed) }));
        }
        return { removed: names, ...(absent.length ? { not_in_bar: absent } : {}), can_make: makeable(host.getState()).length };
      },

      add_to_shopping_list({ items = [], missing_for: drinks = [] }) {
        if (!items.length && !drinks.length) return { error: 'Give items or missing_for.' };
        const before = host.getState();
        let next = before;
        const present = [];
        const ready = [];
        const planned = [];
        for (const { id, raw } of bottles(items, before)) {
          if (before.shopping.includes(id)) present.push(nameOf(id, before));
          else next = App.addIngredient(next, raw, 'shopping');
        }
        for (const name of drinks) {
          const found = findRecipe(name, allRecipes(before));
          if (found.error) return found;
          if (App.matchRecipe(found.recipe, before.inventory).canMake) ready.push(found.recipe.name);
          else {
            planned.push(found.recipe.name);
            next = App.addMissing(next, found.recipe);
          }
        }
        const ids = next.shopping.filter(id => !before.shopping.includes(id));
        const notes = Object.entries(next.shoppingRecipes)
          .map(([id, names]) => [id, names.filter(name => !(before.shoppingRecipes[id] || []).includes(name))]).filter(([, names]) => names.length);
        const added = ids.map(id => nameOf(id, next));
        if (added.length || notes.length) {
          apply(added.length ? 'Added ' + joined(added) + ' to your shopping list' : 'Noted ' + joined(planned) + ' on your shopping list', next, state => ({
            shopping: state.shopping.filter(id => !ids.includes(id)),
            shoppingRecipes: Object.fromEntries(Object.entries(state.shoppingRecipes)
              .map(([id, names]) => [id, names.filter(name => !(notes.find(([key]) => key === id)?.[1] || []).includes(name))])),
          }));
        }
        return {
          added, ...(present.length ? { already_listed: present } : {}), ...(ready.length ? { nothing_missing_for: ready } : {}),
          on_list: host.getState().shopping.length,
        };
      },

      async remove_from_shopping_list({ items }, signal) {
        const before = host.getState();
        const wanted = bottles(items, before);
        const removed = wanted.filter(({ id }) => before.shopping.includes(id)).map(({ id }) => id);
        const absent = wanted.filter(({ id }) => !before.shopping.includes(id)).map(entry => entry.label);
        if (removed.length > removalsWithoutAsking && !await agreed('Remove ' + removed.length + ' items from your shopping list?', 'Remove', signal)) return refused;
        const names = removed.map(id => nameOf(id, before));
        if (names.length) {
          const now = host.getState();
          apply('Removed ' + joined(names) + ' from your shopping list', { ...now, shopping: now.shopping.filter(id => !removed.includes(id)) }, state => ({
            shopping: putBack(state.shopping, before.shopping, removed),
            shoppingRecipes: { ...before.shoppingRecipes, ...state.shoppingRecipes },
          }));
        }
        return { removed: names, ...(absent.length ? { not_on_list: absent } : {}), on_list: host.getState().shopping.length };
      },

      mark_bought({ items }) {
        const before = host.getState();
        const ids = bottles(items, before).map(({ id }) => id);
        const stocked = bottles(items, before).reduce((state, { raw }) => App.addIngredient(state, raw, 'inventory'), before);
        const names = ids.map(id => nameOf(id, stocked));
        const fresh = ids.filter(id => !before.inventory.includes(id));
        const listed = ids.filter(id => before.shopping.includes(id));
        if (fresh.length || listed.length) {
          apply('Moved ' + joined(names) + ' into My Bar', { ...stocked, shopping: stocked.shopping.filter(id => !listed.includes(id)) }, state => ({
            inventory: state.inventory.filter(id => !fresh.includes(id)),
            shopping: putBack(state.shopping, before.shopping, listed),
            shoppingRecipes: { ...before.shoppingRecipes, ...state.shoppingRecipes },
          }));
        }
        return { bought: names, still_to_buy: host.getState().shopping.length, ...progress(before) };
      },

      set_favorite({ drink, favorite }) {
        const state = host.getState();
        const found = findRecipe(drink, allRecipes(state));
        if (found.error) return found;
        const { id, name } = found.recipe;
        if (state.favorites.includes(id) === favorite) return { drink: name, favorite, already: true };
        const wanted = (current, on) => (on ? [...current.favorites.filter(item => item !== id), id] : current.favorites.filter(item => item !== id));
        apply(favorite ? 'Added ' + name + ' to favorites' : 'Removed ' + name + ' from favorites', { ...state, favorites: wanted(state, favorite) },
          current => ({ favorites: favorite ? wanted(current, false) : putBack(current.favorites, state.favorites, [id]) }));
        return { drink: name, favorite };
      },

      async save_recipe(input, signal) {
        const before = host.getState();
        const lines = [];
        for (const line of input.ingredients) {
          const result = readLine(line);
          if (result.error) return result;
          lines.push(result.value);
        }
        const builtIn = App.recipes.find(recipe => phrase(recipe.name) === phrase(input.name));
        if (builtIn) return { error: 'There is already a built-in ' + builtIn.name + '. Save it under another name.' };
        const previous = before.customRecipes.find(recipe => phrase(recipe.name) === phrase(input.name));
        const recipe = App.validateRecipe({ ...input, id: previous?.id || 'custom-' + globalThis.crypto.randomUUID(), ingredients: lines });
        if (!recipe) return { error: 'The recipe needs a name, instructions and an amount for each ingredient.' };
        if (previous && JSON.stringify(previous) === JSON.stringify(recipe)) return { already_saved: recipe.name };
        if (!previous && before.customRecipes.length >= App.maxCustomRecipes) return { error: 'This browser already holds the most recipes it can save.' };
        if (previous && !await agreed('Replace your ' + previous.name + ' recipe?', 'Replace', signal)) return refused;
        const now = host.getState();
        apply(previous ? 'Replaced your ' + recipe.name + ' recipe' : 'Saved ' + recipe.name + ' to your recipes', {
          ...now, selected: recipe.id,
          customRecipes: previous ? now.customRecipes.map(item => (item.id === recipe.id ? recipe : item)) : [...now.customRecipes, recipe],
        }, state => ({
          selected: state.selected === recipe.id ? before.selected : state.selected,
          customRecipes: previous ? state.customRecipes.map(item => (item.id === recipe.id ? previous : item)) : state.customRecipes.filter(item => item.id !== recipe.id),
        }));
        host.show(recipeCard(recipe, host.getState()));
        return { saved: recipe.name, ready: App.matchRecipe(recipe, host.getState().inventory).canMake };
      },

      async delete_recipe({ drink }, signal) {
        const before = host.getState();
        const recipe = before.customRecipes.find(item => phrase(item.name) === phrase(drink));
        if (!recipe) return { error: 'Only the visitor’s own recipes can be deleted, and none is called ' + drink + '.' };
        if (!await agreed('Delete ' + recipe.name + '?', 'Delete', signal)) return refused;
        const now = host.getState();
        apply('Deleted ' + recipe.name, { ...now, customRecipes: now.customRecipes.filter(item => item.id !== recipe.id) }, state => ({
          customRecipes: putBack(state.customRecipes.map(item => item.id), before.customRecipes.map(item => item.id), [recipe.id])
            .map(id => state.customRecipes.find(item => item.id === id) || recipe),
          favorites: before.favorites.includes(recipe.id) ? putBack(state.favorites, before.favorites, [recipe.id]) : state.favorites,
          selected: before.selected === recipe.id ? recipe.id : state.selected,
        }));
        return { deleted: recipe.name };
      },

      find_stand_ins({ ingredient }) {
        const state = host.getState();
        const id = App.ingredientID(ingredient);
        const listed = Object.hasOwn(Assistant.STAND_INS, id) ? Assistant.STAND_INS[id] : [];
        const known = nameOf(id, state);
        const given = label(ingredient, state);
        return {
          ingredient: given, ...(given !== known ? { counts_as: known } : {}),
          in_bar: state.inventory.includes(id) || App.alwaysAvailable.has(id),
          stand_ins: listed.map(other => ({ name: nameOf(other, state), in_bar: state.inventory.includes(other) })),
          note: listed.length ? 'These change the drink.' : 'No listed stand-in. You may suggest one from general knowledge; say it changes the drink.',
        };
      },

      start_timer({ seconds }) {
        const replaced = host.timer.secondsLeft() > 0;
        host.timer.start(seconds);
        const time = seconds < 120 ? seconds + '-second' : Number((seconds / 60).toFixed(1)) + '-minute';
        host.show({ type: 'timer', text: 'Started a ' + time + ' timer', stop: () => host.timer.stop() });
        return { started_seconds: seconds, ...(replaced ? { replaced_running_timer: true } : {}) };
      },

      stop_timer() {
        const stopped = host.timer.secondsLeft() > 0;
        if (stopped) {
          host.timer.stop();
          host.show({ type: 'note', text: 'Stopped the timer' });
        }
        return { stopped };
      },

      undo_last_change() {
        const last = changes.findLast(item => !item.undone);
        if (!last) return { error: 'There is nothing to undo.' };
        last.undo();
        return { undone: last.text };
      },
    };

    async function use(call, signal) {
      const checked = Tools.check(call.name, call.input);
      if (checked.error) return { error: checked.error };
      host.status(working[call.name] || 'Working…');
      try {
        return fit(await run[call.name](checked.value, signal));
      } catch (_) {
        return { error: 'That did not work.' };
      }
    }

    function remember(result) {
      for (const drink of result.drinks || []) namedDrinks.add(drink.name);
      for (const name of [...(result.new_drinks || []), ...(result.choices || []), result.drink, result.saved].filter(Boolean)) namedDrinks.add(name);
    }

    // Real drinks the answer names, in order, longest name first so that
    // "Negroni Sbagliato" does not also count as "Negroni".
    function drinksIn(answer, opened) {
      let rest = phrase(answer);
      const found = [];
      for (const name of [...namedDrinks].sort((a, b) => b.length - a.length)) {
        const at = rest.indexOf(phrase(name));
        if (at < 0) continue;
        rest = rest.replaceAll(phrase(name), match => ' ' + '-'.repeat(match.length - 2) + ' ');
        if (!opened.has(name)) found.push({ name, at });
      }
      return found.sort((a, b) => a.at - b.at).slice(0, 4).map(entry => entry.name);
    }

    async function ask(question, signal) {
      const bar = describeBar(host.getState(), host.timer.secondsLeft());
      const rounds = [];
      const opened = new Set();
      let acted = false;
      const firstChange = changes.length;
      const changed = () => changes.slice(firstChange).some(item => !item.undone) || rounds.flat().some(call => call.result.started_seconds);
      const failed = () => ({ failed: true, changed: changed() });
      const stopped = () => ({ stopped: true, changed: changed() });

      for (;;) {
        host.status(rounds.length ? 'Finishing up…' : 'OmniAgent is thinking…');
        const turn = fitTurn(structuredClone({ question: shortened(question, limits.questionCharacters), history: history.slice(-limits.historyTurns), bar, rounds }));
        const reply = await host.send(turn, signal);
        if (signal.aborted) return stopped();
        if (!reply || typeof reply !== 'object') return failed();

        if (typeof reply.answer === 'string') {
          const text = plainText(reply.answer);
          if (!text) return failed();
          history.push({ from: 'visitor', text: shortened(question, limits.historyCharacters) }, { from: 'omniagent', text: shortened(text, limits.historyCharacters) });
          return { text, drinks: drinksIn(text, opened), changed: changed(), unconfirmed: !acted && claim.test(text.replace(/’/g, "'")) };
        }

        const calls = Array.isArray(reply.calls) ? reply.calls.slice(0, limits.callsPerRound) : [];
        if (!calls.length || rounds.length >= limits.rounds || !calls.every(call => typeof call?.name === 'string')) return failed();
        const round = [];
        rounds.push(round);
        for (const { name, input } of calls) {
          const result = await use({ name, input }, signal);
          round.push({ name, input: input && typeof input === 'object' ? input : {}, result });
          if (signal.aborted) return stopped();
          remember(result);
          if (name === 'open_recipe' && result.drink) opened.add(result.drink);
          if (result.saved) opened.add(result.saved);
          acted ||= !result.error && !['find_drinks', 'find_stand_ins'].includes(name);
        }
      }
    }

    // Open a drink the answer named, without another request.
    const openDrink = drink => void run.open_recipe({ drink });

    return { ask, openDrink, toolNames: Object.keys(run) };
  }

  return { createAgent, describeBar, plainText };
});
