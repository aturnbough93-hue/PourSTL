(function (root, factory) {
  'use strict';
  if (typeof module === 'object' && module.exports) {
    module.exports = factory(require('./recipe-catalog.js'), require('./ingredient-names.js'));
  } else {
    root.PourWeb = factory(pourRecipeCatalog, pourIngredientNames);
  }
})(globalThis, function (catalog, ingredientNames) {
  'use strict';

  // One bottle, one ID: brands, styles and spellings the iPhone app counts as the same ingredient.
  const ingredientAliases = new Map(Object.entries(ingredientNames)
    .flatMap(([id, others]) => [id, ...others].map(name => [name, id])));
  const nameModifiers = ['fresh-', 'chilled-', 'dry-', 'sweet-', 'premium-'];
  const alwaysAvailable = new Set(['ice', 'water']);
  const volumeUnits = ['oz', 'ml'];
  const swaps = {
    'lemon-juice': ['lime-juice', 'Lime juice'],
    'lime-juice': ['lemon-juice', 'Lemon juice'],
    'simple-syrup': ['demerara-syrup', 'Demerara syrup'],
    'demerara-syrup': ['simple-syrup', 'Simple syrup'],
  };
  const countUnits = {
    each: ['', ''], dash: ['dash', 'dashes'], cube: ['cube', 'cubes'],
    twist: ['twist', 'twists'], wedge: ['wedge', 'wedges'], pinch: ['pinch', 'pinches'],
    leaf: ['leaf', 'leaves'], barspoon: ['barspoon', 'barspoons'], part: ['part', 'parts'],
    sprig: ['sprig', 'sprigs'], rinse: ['rinse', 'rinses'], scoop: ['scoop', 'scoops'],
    slice: ['slice', 'slices'], drop: ['drop', 'drops'], tsp: ['tsp', 'tsp'],
    splash: ['splash', 'splashes'], wheel: ['wheel', 'wheels'], piece: ['piece', 'pieces'],
  };
  const units = [...volumeUnits, ...Object.keys(countUnits), 'topUp'];
  const starterInventory = ['gin', 'campari', 'sweet-vermouth'];
  const maxCustomRecipes = 250;

  function normalize(value) {
    return String(value || '').normalize('NFKD').replace(/\p{M}/gu, '').toLowerCase().trim();
  }

  function slug(name) {
    return normalize(name).replace(/['’]/gu, '').replace(/[^\p{L}\p{N}]+/gu, '-').replace(/^-|-$/g, '');
  }

  function ingredientID(name) {
    const id = slug(name);
    if (ingredientAliases.has(id)) return ingredientAliases.get(id);
    const modifier = nameModifiers.find(word => id.startsWith(word) && ingredientAliases.has(id.slice(word.length)));
    return modifier ? ingredientAliases.get(id.slice(modifier.length)) : id;
  }

  function titled(id) {
    const special = { 'creme-de-cacao': 'Crème de Cacao', pimms: 'Pimm’s' };
    return Object.hasOwn(special, id) ? special[id]
      : id.split('-').map(word => word.charAt(0).toUpperCase() + word.slice(1)).join(' ');
  }

  const recipes = catalog.map(recipe => ({
    ...recipe,
    ingredients: recipe.ingredients.map(line => ({ ...line, id: ingredientID(line.name) })),
  })).sort((a, b) => Number(b.id === 'negroni') - Number(a.id === 'negroni') || a.name.localeCompare(b.name));
  // My Bar shows the plain name, not whichever brand a recipe happens to use.
  const catalogNames = new Map();
  for (const { name } of catalog.flatMap(recipe => recipe.ingredients)) {
    const id = ingredientID(name);
    if (slug(name) === id && !catalogNames.has(id)) catalogNames.set(id, name);
  }
  for (const { id } of recipes.flatMap(recipe => recipe.ingredients)) {
    if (!catalogNames.has(id)) catalogNames.set(id, titled(id));
  }

  const recipeIDs = new Set(recipes.map(recipe => recipe.id));
  const inventory = [...catalogNames].map(([id, name]) => ({ id, name }));

  function defaults() {
    return {
      version: 2, inventory: [], shopping: [], servings: 1, unit: 'oz', selected: 'negroni',
      customRecipes: [], ingredientNames: [], favorites: [], shoppingRecipes: {},
    };
  }

  function cleanIDs(value, allowed, currentID = id => id) {
    if (!Array.isArray(value)) return [];
    return [...new Set(value.filter(id => typeof id === 'string').map(currentID).filter(id => allowed.has(id)))];
  }

  // Saved lists may use an ingredient's older ID; keep every recipe each item is for.
  function cleanSources(value) {
    const sources = new Map();
    for (const [key, names] of value && typeof value === 'object' && !Array.isArray(value) ? Object.entries(value) : []) {
      if (!Array.isArray(names)) continue;
      const id = ingredientID(key);
      const known = sources.get(id) || [];
      sources.set(id, [...new Set([...known, ...names.slice(0, 250).map(name => boundedText(name, 80)).filter(Boolean)])].slice(0, 250));
    }
    return sources;
  }

  function boundedServings(value) {
    return typeof value === 'number' && Number.isFinite(value) ? Math.max(1, Math.min(24, Math.trunc(value))) : 1;
  }

  function boundedText(value, limit) {
    return typeof value === 'string' ? value.trim().slice(0, limit) : '';
  }

  function validateRecipe(raw) {
    if (!raw || !/^custom-[a-f0-9-]{36}$/.test(raw.id)) return null;
    const name = boundedText(raw.name, 80);
    const instructions = boundedText(raw.instructions, 1500);
    if (!name || !instructions || !Array.isArray(raw.ingredients)
        || raw.ingredients.length < 1 || raw.ingredients.length > 40) return null;

    const ingredients = [];
    for (const line of raw.ingredients) {
      const ingredientName = boundedText(line?.name, 80);
      const id = ingredientID(ingredientName);
      const unit = line?.unit;
      const amount = unit === 'topUp' ? 0 : line?.amount;
      if (!id || !units.includes(unit) || !Number.isFinite(amount) || amount > 10_000
          || (unit !== 'topUp' && amount <= 0)) return null;
      ingredients.push({
        id, name: ingredientName, amount, unit, optional: line.optional === true, note: boundedText(line.note, 120),
      });
    }
    return {
      id: raw.id, name, instructions, ingredients, garnish: boundedText(raw.garnish, 100),
      glass: boundedText(raw.glass, 40), method: boundedText(raw.method, 40),
      tags: [], image: null,
    };
  }

  function validateState(raw) {
    const fallback = defaults();
    if (!raw || ![1, 2].includes(raw.version)) return fallback;
    const customRecipes = new Map();
    const addedNames = new Map();
    for (const value of Array.isArray(raw.customRecipes) ? raw.customRecipes.slice(0, maxCustomRecipes) : []) {
      const recipe = validateRecipe(value);
      if (recipe) customRecipes.set(recipe.id, recipe);
    }
    for (const value of Array.isArray(raw.ingredientNames) ? raw.ingredientNames.slice(0, 10_000) : []) {
      const name = boundedText(value, 80);
      const id = ingredientID(name);
      if (id && !catalogNames.has(id)) addedNames.set(id, name);
    }
    for (const recipe of customRecipes.values()) {
      for (const { id, name } of recipe.ingredients) {
        if (!catalogNames.has(id) && !addedNames.has(id)) addedNames.set(id, name);
      }
    }
    const allNames = new Map([...catalogNames, ...addedNames]);
    const allRecipes = new Set([...recipeIDs, ...customRecipes.keys()]);
    const stocked = cleanIDs(raw.inventory, allNames, ingredientID);
    const shopping = cleanIDs(raw.shopping, allNames, ingredientID);
    const pending = raw.version === 1 ? shopping.filter(id => !stocked.includes(id)) : shopping;
    const sources = cleanSources(raw.shoppingRecipes);
    return {
      version: 2, inventory: stocked, shopping: pending,
      shoppingRecipes: Object.fromEntries(pending.flatMap(id => sources.get(id)?.length ? [[id, sources.get(id)]] : [])),
      servings: boundedServings(raw.servings), unit: raw.unit === 'ml' ? 'ml' : 'oz',
      selected: allRecipes.has(raw.selected) ? raw.selected : fallback.selected,
      customRecipes: [...customRecipes.values()], ingredientNames: [...addedNames.values()],
      favorites: cleanIDs(raw.favorites, allRecipes),
    };
  }

  function listIngredients(state) {
    return [...inventory, ...state.ingredientNames.map(name => ({ id: ingredientID(name), name }))]
      .sort((a, b) => a.name.localeCompare(b.name));
  }

  function ingredientName(id, state) {
    return catalogNames.get(id) || state.ingredientNames.find(name => ingredientID(name) === id) || titled(id);
  }

  function otherIngredientName(item, query) {
    const words = slug(query).replace(/-/g, ' ');
    if (!words || slug(item.name).replace(/-/g, ' ').includes(words)) return null;
    const other = (Object.hasOwn(ingredientNames, item.id) ? ingredientNames[item.id] : [])
      .find(name => name.replace(/-/g, ' ').includes(words));
    return other ? titled(other) : null;
  }

  function matchesIngredient(item, query) {
    const words = slug(query).replace(/-/g, ' ');
    return !words || slug(item.name).replace(/-/g, ' ').includes(words) || otherIngredientName(item, query) !== null;
  }

  function resolveRecipe(recipe, customRecipes = []) {
    if (recipe?.ingredients) return recipe;
    return [...recipes, ...customRecipes].find(item => item.id === recipe);
  }

  function matchRecipe(recipe, stockIDs) {
    const spec = resolveRecipe(recipe);
    if (!spec) return { canMake: false, missing: [], optionalMissing: [] };
    const stocked = new Set([...stockIDs, ...alwaysAvailable]);
    const missing = spec.ingredients.filter(item => !item.optional && !stocked.has(item.id));
    const optionalMissing = spec.ingredients.filter(item => item.optional && !stocked.has(item.id));
    return { canMake: missing.length === 0, missing, optionalMissing };
  }

  function stockedSwap(item, stockIDs) {
    const swap = Object.hasOwn(swaps, item.id) ? swaps[item.id] : null;
    return volumeUnits.includes(item.unit) && swap && stockIDs.includes(swap[0]) ? swap[1] : null;
  }

  function canMakeWithSwaps(match, stockIDs) {
    return match.missing.length > 0 && match.missing.length <= 2 &&
      match.missing.every(item => stockedSwap(item, stockIDs));
  }

  function searchRecipes(query, filter, state) {
    const terms = normalize(query).split(/\s+/).filter(Boolean);
    return [...recipes, ...state.customRecipes].filter(recipe => {
      if (filter === 'favorites' && !state.favorites.includes(recipe.id)) return false;
      if (filter === 'can-make' && !matchRecipe(recipe, state.inventory).canMake) return false;
      const text = normalize([recipe.name, recipe.method, recipe.glass, ...recipe.tags,
        ...recipe.ingredients.map(item => item.name)].join(' '));
      return terms.every(term => text.includes(term));
    });
  }

  function recipeEmptyState(query, filter) {
    return !normalize(query) && (filter === 'favorites' || filter === 'can-make') ? filter : 'search';
  }

  function formatNumber(value) {
    if (value > 0 && value < 0.001) return Number(value.toPrecision(2)).toString();
    return Number(value.toFixed(3)).toString();
  }

  // Round for display as the iPhone app does: ounces to the quarter, milliliters
  // to the whole number, or to the half below ten.
  function displayVolume(value, unit) {
    if (unit === 'ml') return value >= 10 ? Math.round(value) : Math.round(value * 2) / 2;
    const quarters = Math.round(value * 4) / 4;
    return quarters === 0 && value > 0 ? Math.round(value * 100) / 100 : quarters;
  }

  function formatMeasure(amount, unit, servings, preference) {
    return measureText(amount * boundedServings(servings), unit, preference);
  }

  function measureText(scaled, unit, preference) {
    if (!Number.isFinite(scaled) || scaled < 0) return '—';
    if (volumeUnits.includes(unit)) {
      const target = preference === 'ml' ? 'ml' : 'oz';
      const factor = unit === target ? 1 : unit === 'oz' ? 29.5735 : 1 / 29.5735;
      return formatNumber(displayVolume(scaled * factor, target)) + ' ' + target;
    }
    if (unit === 'topUp') return 'to top';
    if (unit === 'rinse' && scaled === 0) return 'rinse';
    const pair = countUnits[unit === 'dashes' ? 'dash' : unit] || [unit, unit];
    const label = pair[scaled === 1 ? 0 : 1];
    return [formatNumber(scaled), label].filter(Boolean).join(' ');
  }

  function addIngredient(state, rawName, destination) {
    const name = boundedText(rawName, 80);
    const id = ingredientID(name);
    if (!id || !['inventory', 'shopping'].includes(destination)) return state;
    const known = listIngredients(state).some(item => item.id === id);
    return validateState({
      ...state, [destination]: [...state[destination], id],
      ingredientNames: known ? state.ingredientNames : [...state.ingredientNames, name],
    });
  }

  function addMissing(state, recipe) {
    const spec = resolveRecipe(recipe, state.customRecipes);
    if (!spec) return state;
    const missing = matchRecipe(spec, state.inventory).missing.map(item => item.id);
    const shoppingRecipes = { ...state.shoppingRecipes };
    for (const id of missing) {
      const names = Object.hasOwn(shoppingRecipes, id) ? shoppingRecipes[id] : [];
      shoppingRecipes[id] = [...names, spec.name];
    }
    return validateState({ ...state, shopping: [...state.shopping, ...missing], shoppingRecipes });
  }

  function removeShoppingItem(state, id) {
    return validateState({ ...state, shopping: state.shopping.filter(item => item !== id) });
  }

  function shoppingText(state) {
    const names = new Map(listIngredients(state).map(item => [item.id, item.name]));
    const groups = [[], []];
    for (const id of state.shopping) {
      const sources = Object.hasOwn(state.shoppingRecipes, id) ? state.shoppingRecipes[id].slice().sort() : [];
      const line = '• ' + names.get(id);
      if (sources.length) groups[0].push(line + ' — for ' + sources.join(', '));
      else groups[1].push(line);
    }
    return ['PourSTL Shopping List', ...groups.flatMap((lines, i) =>
      lines.length ? [[i === 0 ? 'For recipes' : 'Other items', ...lines.sort()].join('\n')] : [])].join('\n\n');
  }

  function purchase(state, id) {
    if (!state.shopping.includes(id)) return state;
    return validateState({
      ...state, inventory: [...state.inventory, id], shopping: state.shopping.filter(item => item !== id),
    });
  }

  function recipeText(recipe, servings, unit) {
    const spec = resolveRecipe(recipe);
    if (!spec) return '';
    const count = boundedServings(servings);
    return [
      spec.name + ' — ' + count + (count === 1 ? ' serving' : ' servings'),
      [spec.method, spec.glass].filter(Boolean).join(' · '),
      '',
      ...spec.ingredients.map(item => [
        formatMeasure(item.amount, item.unit, count, unit), item.name,
        item.optional ? '(optional)' : '', item.note ? '— ' + item.note : '',
      ].filter(Boolean).join(' ')),
      '', spec.instructions,
      ...(spec.garnish ? ['Garnish: ' + spec.garnish] : []),
      '', 'From PourSTL. Check ingredients and allergies before serving.',
    ].join('\n');
  }

  return {
    inventory, recipes, units, starterInventory, maxCustomRecipes, defaults, validateState,
    validateRecipe, resolveRecipe, listIngredients, ingredientID, ingredientName, alwaysAvailable, matchesIngredient, otherIngredientName, normalize, matchRecipe, searchRecipes, recipeEmptyState, formatMeasure, measureText,
    addIngredient, addMissing, removeShoppingItem, purchase, recipeText, shoppingText, stockedSwap, canMakeWithSwaps,
  };
});
