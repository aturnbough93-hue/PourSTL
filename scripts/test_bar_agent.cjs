'use strict';
// OmniAgent on /try: what its tools do to a visitor's bar, and how a request runs.
const test = require('node:test');
const assert = require('node:assert/strict');
const App = require('../website/demo-core.js');
const Tools = require('../website/bar-agent-tools.js');
const Agent = require('../website/bar-agent.js');

function bar(items = [], extra = {}) {
  let state = App.defaults();
  for (const name of items) state = App.addIngredient(state, name, 'inventory');
  return App.validateState({ ...state, ...extra });
}

// A stand-in for the page: holds the bar, the timer and what the visitor saw.
function page(state = App.defaults(), { replies = [], allow = true } = {}) {
  const seen = { sent: [], shown: [], asked: [], timer: 0, state };
  const host = {
    getState: () => seen.state,
    setState: next => { seen.state = next; },
    timer: { secondsLeft: () => seen.timer, start: seconds => { seen.timer = seconds; }, stop: () => { seen.timer = 0; } },
    confirm: async request => { seen.asked.push(request); return typeof allow === 'function' ? allow(request) : allow; },
    show: item => { seen.shown.push(item); },
    status: () => {},
    send: async turn => {
      seen.sent.push(JSON.parse(JSON.stringify(turn)));
      const next = replies.shift();
      return typeof next === 'function' ? next(turn) : next;
    },
  };
  return { host, seen, agent: Agent.createAgent(host) };
}
const use = (name, input = {}) => ({ calls: [{ name, input }] });
const say = answer => ({ answer });
const ask = (agent, question) => agent.ask(question, new AbortController().signal);

// Runs one tool the way a request would and returns what the model is told.
async function run(state, name, input, options = {}) {
  const { agent, seen } = page(state, { ...options, replies: [use(name, input), say('Done.')] });
  const outcome = await ask(agent, 'Please');
  return { result: seen.sent[1].rounds[0][0].result, seen, agent, outcome };
}

test('every tool the model is offered is one the page can run, and nothing else runs', async () => {
  assert.deepEqual(Object.keys(Tools.tools).sort(), page().agent.toolNames.sort());
  for (const [name, tool] of Object.entries(Tools.tools)) {
    assert.match(name, /^[a-z_]{3,40}$/);
    assert.ok(tool.description.length > 20 && tool.description.length < 400, name);
    assert.equal(tool.parameters.type, 'object');
    assert.equal(tool.parameters.additionalProperties, false);
  }
  for (const name of ['constructor', '__proto__', 'eval', 'fetch']) {
    const { result, seen } = await run(bar(['Gin']), name, { items: ['Gin'] });
    assert.match(result.error, /no such tool/i);
    assert.deepEqual(seen.state, bar(['Gin']));
  }
});

test('inputs are checked and tidied before a tool runs', () => {
  assert.deepEqual(Tools.check('add_to_bar', { items: [' Gin ', '', 'Campari'], secret: 1 }), { value: { items: ['Gin', 'Campari'] } });
  assert.deepEqual(Tools.check('add_to_bar', { items: 'Gin' }), { value: { items: ['Gin'] } });
  assert.deepEqual(Tools.check('open_recipe', { drink: 'Negroni', servings: '4', unit: 'ML' }), { value: { drink: 'Negroni', servings: 4, unit: 'ml' } });
  assert.deepEqual(Tools.check('open_recipe', { drink: null, servings: 2 }), { value: { servings: 2 } });
  assert.deepEqual(Tools.check('set_favorite', { drink: 'Negroni', favorite: 'false' }), { value: { drink: 'Negroni', favorite: false } });
  assert.match(Tools.check('add_to_bar', {}).error, /items/);
  assert.match(Tools.check('add_to_bar', { items: [] }).error, /items/);
  assert.match(Tools.check('add_to_bar', { items: Array(40).fill('Gin') }).error, /items/);
  assert.match(Tools.check('add_to_bar', { items: [{ name: 'Gin' }] }).error, /items/);
  assert.match(Tools.check('open_recipe', { servings: 0.5 }).error, /servings/);
  assert.match(Tools.check('open_recipe', { servings: 99 }).error, /servings/);
  assert.match(Tools.check('open_recipe', { unit: 'cups' }).error, /unit/);
  assert.match(Tools.check('start_timer', { seconds: 'soon' }).error, /seconds/);
  for (const bad of [null, 'text', ['list']]) assert.match(Tools.check('add_to_bar', bad).error, /items/);
});

test('adding bottles fills My Bar, says what became possible, and can be undone', async () => {
  const { result, seen } = await run(bar(['Gin', 'Campari']), 'add_to_bar', { items: ['Carpano Antica', 'gin'] });
  assert.deepEqual(result.added, ['Sweet Vermouth']);
  assert.deepEqual(result.already_there, ['Gin']);
  assert.ok(result.new_drinks.includes('Negroni'));
  assert.equal(result.can_make, App.recipes.filter(recipe => App.matchRecipe(recipe, seen.state.inventory).canMake).length);
  assert.deepEqual(seen.state.inventory, ['gin', 'campari', 'sweet-vermouth']);
  const [change] = seen.shown;
  assert.equal(change.text, 'Added Sweet Vermouth (Carpano Antica) to My Bar');
  assert.deepEqual(result.counted_as, { 'Carpano Antica': 'Sweet Vermouth' });
  change.undo();
  assert.deepEqual(seen.state.inventory, ['gin', 'campari']);
});

test('undo reverses only its own change', async () => {
  const { seen } = await run(bar(['Gin']), 'add_to_bar', { items: ['Campari', 'House Bitters'] });
  assert.deepEqual(seen.state.ingredientNames, ['House Bitters']);
  seen.state = App.addIngredient(seen.state, 'Aperol', 'inventory');
  seen.shown[0].undo();
  assert.deepEqual(seen.state.inventory, ['gin', 'aperol']);
  assert.deepEqual(seen.state.ingredientNames, []);
  const once = seen.state;
  seen.shown[0].undo();
  assert.deepEqual(seen.state, once);
});

test('an item no recipe uses is still added, and the model is told', async () => {
  const { result } = await run(bar(), 'add_to_bar', { items: ['Unicorn Syrup'] });
  assert.deepEqual(result.added, ['Unicorn Syrup']);
  assert.deepEqual(result.not_in_any_recipe, ['Unicorn Syrup']);
});

test('removing bottles asks first only when it would clear more than three', async () => {
  const stocked = ['Gin', 'Campari', 'Sweet Vermouth', 'Dry Vermouth', 'Lime Juice'];
  const few = await run(bar(stocked), 'remove_from_bar', { items: ['gin', 'Rum'] });
  assert.deepEqual(few.result.removed, ['Gin']);
  assert.deepEqual(few.result.not_in_bar, ['Rum']);
  assert.deepEqual(few.seen.asked, []);
  few.seen.shown[0].undo();
  assert.deepEqual([...few.seen.state.inventory].sort(), [...bar(stocked).inventory].sort());

  const refused = await run(bar(stocked), 'remove_from_bar', { items: stocked }, { allow: false });
  assert.equal(refused.seen.asked.length, 1);
  assert.match(refused.seen.asked[0].text, /Remove 5 items from My Bar\?/);
  assert.match(refused.result.error, /said no/i);
  assert.deepEqual(refused.seen.state, bar(stocked));
  assert.deepEqual(refused.seen.shown, []);

  const allowed = await run(bar(stocked), 'remove_from_bar', { items: stocked });
  assert.deepEqual(allowed.seen.state.inventory, []);
});

test('the shopping list takes named items and whatever a drink is missing', async () => {
  const { result, seen } = await run(bar(['Gin']), 'add_to_shopping_list', { items: ['Tonic'], missing_for: ['Negroni'] });
  assert.deepEqual(result.added, ['Tonic Water', 'Campari', 'Sweet Vermouth']);
  assert.deepEqual(seen.state.shoppingRecipes.campari, ['Negroni']);
  assert.equal(seen.shown[0].text, 'Added Tonic Water, Campari and Sweet Vermouth to your shopping list');
  seen.shown[0].undo();
  assert.deepEqual(seen.state.shopping, []);
  assert.deepEqual(seen.state.shoppingRecipes, {});

  const ready = await run(bar(['Gin', 'Campari', 'Sweet Vermouth']), 'add_to_shopping_list', { missing_for: ['Negroni'] });
  assert.deepEqual(ready.result.nothing_missing_for, ['Negroni']);
  assert.deepEqual(ready.seen.shown, []);
  assert.match((await run(bar(), 'add_to_shopping_list', {})).result.error, /items or missing_for/);
  assert.match((await run(bar(), 'add_to_shopping_list', { missing_for: ['Nothing Like This'] })).result.error, /No recipe called Nothing Like This/);
});

test('undoing a shopping change keeps items and recipe notes that were there before', async () => {
  const before = App.addMissing(bar(['Gin']), 'negroni');
  const { seen } = await run(before, 'add_to_shopping_list', { missing_for: ['Americano'] });
  assert.ok(seen.state.shoppingRecipes.campari.includes('Americano'));
  seen.shown[0].undo();
  assert.deepEqual(seen.state, before);
});

test('bought items move into My Bar and off the list', async () => {
  const start = App.addMissing(bar(['Gin']), 'negroni');
  const { result, seen } = await run(start, 'mark_bought', { items: ['campari', 'sweet vermouth', 'lemons'] });
  assert.deepEqual(result.bought, ['Campari', 'Sweet Vermouth', 'Lemon Juice']);
  assert.ok(result.new_drinks.includes('Negroni'));
  assert.deepEqual(seen.state.shopping, []);
  assert.deepEqual(seen.state.inventory, ['gin', 'campari', 'sweet-vermouth', 'lemon-juice']);
  seen.shown[0].undo();
  assert.deepEqual(seen.state, start);
  const taken = await run(start, 'remove_from_shopping_list', { items: ['campari', 'gin'] });
  assert.deepEqual(taken.result.removed, ['Campari']);
  assert.deepEqual(taken.result.not_on_list, ['Gin']);
  taken.seen.shown[0].undo();
  assert.deepEqual(taken.seen.state.shoppingRecipes, start.shoppingRecipes);
  assert.deepEqual([...taken.seen.state.shopping].sort(), [...start.shopping].sort());
});

test('opening a recipe gives exact scaled measures from the page, not from the model', async () => {
  const { result, seen } = await run(bar(['Gin', 'Campari']), 'open_recipe', { drink: 'a negroni', servings: 4, unit: 'ml' });
  assert.equal(seen.state.selected, 'negroni');
  assert.equal(seen.state.servings, 4);
  assert.equal(seen.state.unit, 'ml');
  assert.equal(result.drink, 'Negroni');
  assert.equal(result.servings, 4);
  assert.ok(result.measures.includes('118 ml Gin'));
  assert.deepEqual(result.missing, ['Sweet Vermouth']);
  const [card] = seen.shown;
  assert.equal(card.type, 'recipe');
  assert.equal(card.title, 'Negroni');
  assert.deepEqual(card.measures, result.measures);
  const again = await run(seen.state, 'open_recipe', { servings: 1 });
  assert.equal(again.result.drink, 'Negroni');
  assert.equal(again.seen.state.servings, 1);
});

test('a recipe with measures but no mixing steps says so instead of passing off a placeholder', async () => {
  const listed = App.recipes.find(recipe => recipe.tags.includes('catalog'));
  const { result, seen } = await run(bar(), 'open_recipe', { drink: listed.name });
  assert.equal(result.steps, undefined);
  assert.match(result.note, /no mixing steps/i);
  assert.equal(seen.shown[0].steps, '');
  const full = await run(bar(), 'open_recipe', { drink: 'Negroni' });
  assert.match(full.result.steps, /stir/i);
});

test('an unclear or unknown drink name returns choices rather than a guess', async () => {
  const many = await run(bar(), 'open_recipe', { drink: 'Sour' });
  assert.match(many.result.error, /more than one/i);
  assert.ok(many.result.choices.length > 1 && many.result.choices.length <= 8);
  assert.equal(many.seen.state.selected, App.defaults().selected);
  const none = await run(bar(), 'open_recipe', { drink: 'Zzz Fizz' });
  assert.match(none.result.error, /No recipe called Zzz Fizz/);
});

test('finding drinks respects the bar, required ingredients and favorites', async () => {
  const state = bar(['Gin', 'Campari', 'Sweet Vermouth', 'Lime Juice', 'Simple Syrup', 'White Rum'], { favorites: ['daiquiri'] });
  const ready = await run(state, 'find_drinks', { show: 'ready' });
  const makeable = App.recipes.filter(recipe => App.matchRecipe(recipe, state.inventory).canMake);
  assert.equal(ready.result.total, makeable.length);
  assert.ok(ready.result.drinks.length <= 8);
  assert.ok(ready.result.drinks.every(drink => drink.ready === true && drink.uses.length > 0));
  assert.deepEqual(ready.seen.shown, []);

  const rum = await run(state, 'find_drinks', { with_ingredients: ['Bacardi'], show: 'ready' });
  assert.ok(rum.result.drinks.some(drink => drink.name === 'Daiquiri'));
  const almost = await run(state, 'find_drinks', { show: 'almost', search: 'martini' });
  assert.ok(almost.result.drinks.every(drink => drink.missing.length >= 1 && drink.missing.length <= 2));
  const favorites = await run(state, 'find_drinks', { show: 'favorites' });
  assert.deepEqual(favorites.result.drinks.map(drink => drink.name), ['Daiquiri']);
  const mine = await run(state, 'find_drinks', { show: 'mine' });
  assert.equal(mine.result.total, 0);
  assert.match(mine.result.note, /nothing/i);
});

test('search understands loose words, whole ingredients and brands', async () => {
  const names = async input => (await run(bar(), 'find_drinks', input)).result.drinks.map(drink => drink.name);
  assert.equal((await names({ search: 'negronis' }))[0], 'Negroni');
  assert.equal((await names({ search: 'an Old Fashioned cocktail' }))[0], 'Old Fashioned');
  const mezcal = await run(bar(), 'find_drinks', { search: 'mezcal' });
  assert.ok(mezcal.result.drinks.every(drink => drink.uses.some(name => /mezcal/i.test(name))));
  const gin = await run(bar(), 'find_drinks', { search: 'gin' });
  const usesGin = App.recipes.filter(recipe => recipe.ingredients.some(line => line.id === 'gin'));
  assert.equal(gin.result.total, usesGin.length);
  const partial = await run(bar(), 'find_drinks', { search: 'mezcal zeppelin' });
  assert.ok(partial.result.total > 0);
  assert.match(partial.result.note, /part/i);
});

test('stand-ins come from the curated list and say what is in the bar', async () => {
  const { result } = await run(bar(['Aperol']), 'find_stand_ins', { ingredient: 'Campari' });
  assert.deepEqual(result.stand_ins, [{ name: 'Aperol', in_bar: true }]);
  assert.equal(result.in_bar, false);
  const none = await run(bar(), 'find_stand_ins', { ingredient: 'Bénédictine' });
  assert.deepEqual(none.result.stand_ins, []);
  assert.match(none.result.note, /general knowledge/i);
});

const smoky = {
  name: 'Smoky Negroni', instructions: 'Stir with ice and strain over fresh ice.', glass: 'Rocks',
  ingredients: [{ name: 'Mezcal', amount: 1, unit: 'ounce' }, { name: 'Campari', amount: '1', unit: 'oz' },
    { name: 'Sweet Vermouth', amount: 3, unit: 'cl' }, { name: 'Orange Bitters', amount: 2, unit: 'dashes' }, { name: 'Soda Water', unit: 'top' }],
};

test('a described recipe is saved, opened, and removed again by undo', async () => {
  const { result, seen } = await run(bar(), 'save_recipe', smoky);
  assert.equal(result.saved, 'Smoky Negroni');
  const [saved] = seen.state.customRecipes;
  assert.equal(seen.state.selected, saved.id);
  assert.deepEqual(saved.ingredients.map(line => [line.name, line.amount, line.unit]),
    [['Mezcal', 1, 'oz'], ['Campari', 1, 'oz'], ['Sweet Vermouth', 30, 'ml'], ['Orange Bitters', 2, 'dash'], ['Soda Water', 0, 'topUp']]);
  assert.equal(seen.shown[0].text, 'Saved Smoky Negroni to your recipes');
  seen.shown[0].undo();
  assert.deepEqual(seen.state, bar());
  assert.match((await run(bar(), 'save_recipe', { ...smoky, name: 'Negroni' })).result.error, /already.*Negroni/i);
  assert.match((await run(bar(), 'save_recipe', { ...smoky, ingredients: [{ name: 'Gin', amount: -1, unit: 'oz' }] })).result.error, /Gin/);
  assert.match((await run(bar(), 'save_recipe', { ...smoky, ingredients: [{ name: 'Gin', amount: 1, unit: 'handful' }] })).result.error, /handful/);
});

test('replacing or deleting an own recipe always asks, and undo brings it back', async () => {
  const saved = (await run(bar(), 'save_recipe', smoky)).seen.state;
  const own = { ...saved, favorites: [saved.customRecipes[0].id] };
  const same = await run(own, 'save_recipe', smoky);
  assert.equal(same.result.already_saved, 'Smoky Negroni');
  assert.deepEqual(same.seen.asked, []);

  const kept = await run(own, 'save_recipe', { ...smoky, glass: 'Coupe' }, { allow: false });
  assert.match(kept.seen.asked[0].text, /Replace your Smoky Negroni recipe\?/);
  assert.deepEqual(kept.seen.state, own);
  const replaced = await run(own, 'save_recipe', { ...smoky, glass: 'Coupe' });
  assert.equal(replaced.seen.state.customRecipes[0].glass, 'Coupe');
  assert.equal(replaced.seen.state.customRecipes.length, 1);
  replaced.seen.shown[0].undo();
  assert.equal(replaced.seen.state.customRecipes[0].glass, 'Rocks');

  const refused = await run(own, 'delete_recipe', { drink: 'Smoky Negroni' }, { allow: false });
  assert.match(refused.seen.asked[0].text, /Delete Smoky Negroni\?/);
  assert.deepEqual(refused.seen.state, own);
  const deleted = await run(own, 'delete_recipe', { drink: 'smoky negroni' });
  assert.deepEqual(deleted.seen.state.customRecipes, []);
  assert.deepEqual(deleted.seen.state.favorites, []);
  deleted.seen.shown[0].undo();
  assert.deepEqual(deleted.seen.state.customRecipes, own.customRecipes);
  assert.deepEqual(deleted.seen.state.favorites, own.favorites);
  const builtIn = await run(own, 'delete_recipe', { drink: 'Daiquiri' });
  assert.match(builtIn.result.error, /own recipes/i);
  assert.deepEqual(builtIn.seen.asked, []);
});

test('favorites, the timer and undo work by asking', async () => {
  const liked = await run(bar(), 'set_favorite', { drink: 'Daiquiri', favorite: true });
  assert.deepEqual(liked.seen.state.favorites, ['daiquiri']);
  liked.seen.shown[0].undo();
  assert.deepEqual(liked.seen.state.favorites, []);
  assert.equal((await run(bar(), 'set_favorite', { drink: 'Daiquiri', favorite: false })).result.already, true);

  const timed = await run(bar(), 'start_timer', { seconds: 45 });
  assert.equal(timed.seen.timer, 45);
  assert.equal(timed.seen.shown[0].type, 'timer');
  assert.equal((await run(bar(), 'stop_timer', {})).result.stopped, false);

  const { agent, seen } = page(bar(['Gin']), { replies: [
    use('add_to_bar', { items: ['Campari'] }), say('Added Campari.'),
    use('undo_last_change'), say('Undone.'),
    use('undo_last_change'), say('Nothing to undo.'),
  ] });
  await ask(agent, 'Add Campari');
  await ask(agent, 'Undo that');
  assert.deepEqual(seen.state.inventory, ['gin']);
  assert.equal(seen.shown[0].undone, true);
  assert.equal(seen.sent[3].rounds[0][0].result.undone, 'Added Campari to My Bar');
  await ask(agent, 'Undo again');
  assert.match(seen.sent[5].rounds[0][0].result.error, /nothing to undo/i);
});

test('a request sends only the names it needs, and never recipe notes, ids or measures', async () => {
  let state = bar(['Gin', 'House Bitters'], { favorites: ['daiquiri'], servings: 2 });
  state = App.addIngredient(state, 'Campari', 'shopping');
  state = App.validateState({ ...state, customRecipes: [{ id: 'custom-7d8cc6b0-4650-4b35-a9b7-a465a1e3352d', name: 'House Fizz', instructions: 'PRIVATE METHOD', ingredients: [{ name: 'Gin', amount: 1, unit: 'oz', note: 'PRIVATE NOTE' }] }] });
  const { agent, seen } = page(state, { replies: [say('Hello!')] });
  const outcome = await ask(agent, 'Hi');
  assert.equal(outcome.text, 'Hello!');
  assert.deepEqual(Object.keys(seen.sent[0]).sort(), ['bar', 'history', 'question', 'rounds']);
  assert.deepEqual(seen.sent[0].bar, {
    stocked: ['Gin', 'House Bitters'], shopping: ['Campari'], favorites: ['Daiquiri'], own_recipes: ['House Fizz'],
    open_recipe: 'Negroni', servings: 2, unit: 'oz', timer_seconds: 0,
    can_make: App.recipes.filter(recipe => App.matchRecipe(recipe, state.inventory).canMake).length + 1,
    recipes: App.recipes.length + 1,
  });
  assert.doesNotMatch(JSON.stringify(seen.sent), /PRIVATE|custom-/);
});

test('a very full bar is shortened to fit, and says how many names were left out', () => {
  let state = App.defaults();
  state = App.validateState({ ...state, inventory: App.inventory.map(item => item.id) });
  const sent = Agent.describeBar(state, 0);
  assert.ok(sent.stocked.length <= Tools.limits.names.stocked);
  assert.equal(sent.stocked.length + sent.stocked_not_shown, App.inventory.length);
  assert.ok(JSON.stringify(sent).length <= Tools.limits.barCharacters);
});

test('follow-up requests carry the recent conversation, shortened', async () => {
  const { agent, seen } = page(bar(), { replies: Array.from({ length: 6 }, (_, i) => say('Answer ' + i + ' ' + 'x'.repeat(900))) });
  for (let i = 0; i < 6; i += 1) await ask(agent, 'Question ' + i);
  const { history } = seen.sent[5];
  assert.equal(history.length, Tools.limits.historyTurns);
  assert.deepEqual(history.map(turn => turn.from), ['visitor', 'omniagent', 'visitor', 'omniagent', 'visitor', 'omniagent']);
  assert.equal(history.at(-2).text, 'Question 4');
  assert.ok(history.every(turn => turn.text.length <= Tools.limits.historyCharacters));
});

test('several tools in one request run in order and share one answer', async () => {
  const { agent, seen } = page(bar(), { replies: [
    { calls: [{ name: 'add_to_bar', input: { items: ['Gin', 'Campari', 'Sweet Vermouth'] } }, { name: 'find_drinks', input: { show: 'ready' } }] },
    use('open_recipe', { drink: 'Negroni', servings: 2 }),
    say('**Your bar** can make a Negroni, and an Americano is close.\n\n- Negroni\n- [Milano-Torino](https://x.example)'),
  ] });
  const outcome = await ask(agent, 'I have gin, Campari and sweet vermouth. Make me something for 2.');
  assert.equal(outcome.text, 'Your bar can make a Negroni, and an Americano is close.\n\n• Negroni\n• Milano-Torino');
  assert.equal(outcome.changed, true);
  assert.deepEqual(seen.shown.map(item => item.type), ['change', 'recipe']);
  assert.equal(seen.sent[2].rounds.length, 2);
  assert.equal(seen.sent[2].rounds[0].length, 2);
  assert.ok(seen.sent[2].rounds[0][1].result.drinks.some(drink => drink.name === 'Negroni'));
  assert.deepEqual(seen.sent[0].bar, seen.sent[2].bar);
});

test('a reply offers buttons only for real drinks it names that are not already open', async () => {
  const { agent } = page(bar(['White Rum', 'Lime Juice', 'Simple Syrup']), { replies: [
    use('find_drinks', { search: 'daiquiri' }), say('Try a Daiquiri, or a Moon Laser.'),
  ] });
  assert.deepEqual((await ask(agent, 'Something with rum')).drinks, ['Daiquiri']);
});

test('a drink saved in this conversation is not mistaken for the one it is named after', async () => {
  const { agent } = page(bar(), { replies: [
    use('open_recipe', { drink: 'Negroni' }), say('Here is the Negroni.'), use('save_recipe', smoky), say('Saved as Smoky Negroni.'), say('Your Smoky Negroni is there.'),
  ] });
  await ask(agent, 'Show me a Negroni');
  assert.deepEqual((await ask(agent, 'Save it with mezcal')).drinks, []);
  assert.deepEqual((await ask(agent, 'Is it saved?')).drinks, ['Smoky Negroni']);
});

test('the model cannot loop forever', async () => {
  const { agent, seen } = page(bar(), { replies: Array.from({ length: 20 }, () => use('find_drinks', { show: 'ready' })) });
  const outcome = await ask(agent, 'Loop');
  assert.equal(outcome.failed, true);
  assert.equal(seen.sent.length, Tools.limits.rounds + 1);
});

test('a broken reply fails safely and keeps finished changes visible', async () => {
  for (const reply of [null, undefined, {}, { calls: [] }, { calls: 'x' }, { answer: '   ' }, { answer: 5 }, { calls: [{ name: 5 }] }]) {
    const { agent, seen } = page(bar(['Gin']), { replies: [reply] });
    const outcome = await ask(agent, 'Hi');
    assert.equal(outcome.failed, true, JSON.stringify(reply));
    assert.equal(outcome.changed, false);
    assert.deepEqual(seen.state, bar(['Gin']));
  }
  const { agent, seen } = page(bar(), { replies: [use('add_to_bar', { items: ['Gin'] }), null] });
  const outcome = await ask(agent, 'Add gin');
  assert.deepEqual([outcome.failed, outcome.changed], [true, true]);
  assert.deepEqual(seen.state.inventory, ['gin']);
});

test('stopping cancels the request and nothing more is changed', async () => {
  const controller = new AbortController();
  const { agent, seen } = page(bar(), { replies: [() => { controller.abort(); return use('add_to_bar', { items: ['Gin'] }); }] });
  const outcome = await agent.ask('Add gin', controller.signal);
  assert.equal(outcome.stopped, true);
  assert.deepEqual(seen.state.inventory, []);
  assert.deepEqual(seen.sent.length, 1);
});

test('an answer that claims a change that never happened is flagged', async () => {
  const claimed = page(bar(), { replies: [say("I've added gin to your bar.")] });
  assert.equal((await ask(claimed.agent, 'Add gin')).unconfirmed, true);
  const real = page(bar(), { replies: [use('add_to_bar', { items: ['Gin'] }), say("I've added gin to your bar.")] });
  assert.equal((await ask(real.agent, 'Add gin')).unconfirmed, false);
  const plain = page(bar(), { replies: [say('A Negroni is equal parts gin, Campari and sweet vermouth.')] });
  assert.equal((await ask(plain.agent, 'What is a Negroni?')).unconfirmed, false);
});

test('what the model is told always fits the request limits', async () => {
  const long = 'x'.repeat(80);
  const custom = { id: 'custom-7d8cc6b0-4650-4b35-a9b7-a465a1e3352d', name: 'Long One', instructions: 'y'.repeat(1500),
    ingredients: Array.from({ length: 40 }, (_, i) => ({ name: (i + long).slice(0, 80), amount: 1, unit: 'oz', note: 'z'.repeat(120) })) };
  const { result } = await run(App.validateState({ ...App.defaults(), customRecipes: [custom] }), 'open_recipe', { drink: 'Long One' });
  assert.ok(JSON.stringify(result).length <= Tools.limits.resultCharacters);
  assert.equal(result.drink, 'Long One');
  const { agent, seen } = page(App.validateState({ ...App.defaults(), customRecipes: [custom] }), {
    replies: [...Array.from({ length: 4 }, () => ({ calls: Array.from({ length: 6 }, () => ({ name: 'open_recipe', input: { drink: 'Long One' } })) })), say('Done.')],
  });
  await ask(agent, 'q'.repeat(500));
  for (const turn of seen.sent) assert.ok(Buffer.byteLength(JSON.stringify(turn)) <= Tools.limits.turnBytes);
});
