(function () {
  'use strict';
  const App = window.PourWeb;
  if (!App) return;
  const Assistant = window.PourAssistant;
  const $ = id => document.getElementById(id);
  const storageKey = 'pour.browser-demo.v1';
  let state = App.defaults();
  let storageAvailable = true;
  let filter = 'all';
  let query = '';
  let inventoryQuery = '';
  let editorID = null;
  let timerEndsAt = 0;
  let timerTick;
  let agentTimer = null;
  let copyFeedbackTimeout;
  const compact = window.matchMedia('(max-width: 1000px)');
  const singleColumn = window.matchMedia('(max-width: 700px)');
  let inventoryExpanded = !compact.matches;

  try {
    const saved = window.localStorage.getItem(storageKey);
    if (saved) state = App.validateState(JSON.parse(saved));
  } catch (_) {
    storageAvailable = false;
  }

  function node(tag, className, text) {
    const result = document.createElement(tag);
    if (className) result.className = className;
    if (text !== undefined) result.textContent = text;
    return result;
  }

  function checkIcon() {
    const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
    svg.setAttribute('viewBox', '0 0 24 24');
    svg.setAttribute('aria-hidden', 'true');
    const path = document.createElementNS(svg.namespaceURI, 'path');
    path.setAttribute('d', 'm5 12 4 4L19 6');
    svg.append(path);
    return svg;
  }

  function feedback(message) {
    $('feedback').textContent = message;
  }

  function storageNote() {
    $('storage-note').textContent = storageAvailable
      ? 'Saved in this browser'
      : 'Storage unavailable. Changes last for this tab only.';
  }

  function save() {
    try {
      window.localStorage.setItem(storageKey, JSON.stringify(state));
      storageAvailable = true;
    } catch (_) {
      storageAvailable = false;
    }
    storageNote();
  }

  function currentRecipe() {
    return App.resolveRecipe(state.selected, state.customRecipes);
  }

  function trackFeature(name) {
    window.PourFeatureAnalytics?.track(name);
  }

  function trackAppOpen() {
    if (document.visibilityState === 'hidden') return;
    document.removeEventListener('visibilitychange', trackAppOpen);
    trackFeature('app_open');
  }

  function renderInventory() {
    const results = App.listIngredients(state).filter(item => App.matchesIngredient(item, inventoryQuery));
    results.sort((a, b) => Number(state.inventory.includes(b.id)) - Number(state.inventory.includes(a.id)));
    const container = $('inventory');
    container.replaceChildren();
    $('inventory-empty').hidden = results.length > 0;
    $('starter-bar').hidden = state.inventory.length > 0;
    for (const item of results) {
      const label = node('label', 'inventory-option');
      const input = node('input');
      input.type = 'checkbox';
      input.value = item.id;
      input.checked = state.inventory.includes(item.id);
      input.addEventListener('change', () => {
        state.inventory = input.checked
          ? [...state.inventory, item.id]
          : state.inventory.filter(id => id !== item.id);
        const wasChecked = input.checked;
        trackFeature(wasChecked ? 'my_bar_add' : 'my_bar_remove');
        render();
        save();
        container.querySelector('input[value="' + item.id + '"]')?.focus({ preventScroll: true });
        feedback(item.name + (wasChecked ? ' stocked.' : ' removed from My Bar.'));
      });
      const name = node('span', '', item.name);
      const otherName = App.otherIngredientName(item, inventoryQuery);
      if (otherName) name.append(node('span', 'ingredient-note', 'includes ' + otherName));
      label.append(input, name);
      container.append(label);
    }
  }

  function renderShopping() {
    const names = new Map(App.listIngredients(state).map(item => [item.id, item.name]));
    $('shopping').replaceChildren();
    $('shopping-empty').hidden = state.shopping.length > 0;
    $('copy-shopping').disabled = state.shopping.length === 0;
    $('shopping-copy-fallback').hidden = true;
    for (const id of state.shopping) {
      const name = names.get(id);
      const row = node('li', 'shopping-item');
      const actions = node('div', 'shopping-actions');
      const purchase = node('button', '', 'Purchased');
      purchase.type = 'button';
      purchase.setAttribute('aria-label', 'Mark ' + name + ' purchased and add to My Bar');
      purchase.addEventListener('click', () => {
        const alreadyStocked = state.inventory.includes(id);
        state = App.purchase(state, id);
        if (!alreadyStocked && state.inventory.includes(id)) trackFeature('my_bar_add');
        render();
        save();
        $('shopping-name').focus({ preventScroll: true });
        feedback(name + ' purchased and added to My Bar.');
      });
      const remove = node('button', '', 'Remove');
      remove.type = 'button';
      remove.setAttribute('aria-label', 'Remove ' + name + ' from shopping list');
      remove.addEventListener('click', () => {
        state = App.removeShoppingItem(state, id);
        render();
        save();
        $('shopping-name').focus({ preventScroll: true });
        feedback(name + ' removed from shopping list.');
      });
      actions.append(purchase, remove);
      const sources = Object.hasOwn(state.shoppingRecipes, id) ? state.shoppingRecipes[id] : [];
      const label = node('span', '', name);
      if (sources.length) label.append(node('span', 'ingredient-note', 'for ' + sources.join(', ')));
      row.append(label, actions);
      $('shopping').append(row);
    }
  }

  function renderRecipes() {
    const results = App.searchRecipes(query, filter, state);
    // Keep the selected recipe visible when a search or availability filter changes.
    if (results.length && !results.some(recipe => recipe.id === state.selected)) {
      state.selected = results[0].id;
    }
    $('recipes').replaceChildren();
    const emptyState = results.length ? null : App.recipeEmptyState(query, filter);
    $('no-results').hidden = !emptyState;
    for (const name of ['search', 'favorites', 'can-make']) {
      $('empty-' + name).hidden = emptyState !== name;
    }
    $('all-filter').setAttribute('aria-pressed', String(filter === 'all'));
    $('ready-filter').setAttribute('aria-pressed', String(filter === 'can-make'));
    $('favorites-filter').setAttribute('aria-pressed', String(filter === 'favorites'));
    document.querySelector('.detail-panel').hidden = results.length === 0;
    for (const recipe of results) {
      const match = App.matchRecipe(recipe, state.inventory);
      const button = node('button', 'recipe-button');
      button.type = 'button';
      button.dataset.recipe = recipe.id;
      button.setAttribute('aria-current', String(state.selected === recipe.id));
      const label = node('span', '', recipe.name);
      const status = node('span', `availability${match.canMake ? ' ready' : ''}`);
      if (match.canMake) status.append(checkIcon());
      status.append(document.createTextNode(match.canMake ? 'Can make' :
        App.canMakeWithSwaps(match, state.inventory) ? 'Can make with swaps' : `Missing ${match.missing.length}`));
      button.append(label, status);
      button.addEventListener('click', () => {
        if (state.selected !== recipe.id || singleColumn.matches) trackFeature('recipe_view');
        state.selected = recipe.id;
        renderRecipes();
        renderDetail();
        save();
        if (singleColumn.matches) {
          $('recipe-title').focus({ preventScroll: true });
          document.querySelector('.detail-panel').scrollIntoView({ block: 'start' });
        } else {
          document.querySelector(`[data-recipe="${recipe.id}"]`).focus({ preventScroll: true });
        }
      });
      $('recipes').append(button);
    }
    return results.length;
  }

  function renderMedia(recipe) {
    const media = $('recipe-media');
    // Preserve the image on quantity changes to avoid a distracting reload.
    if (media.dataset.recipe === recipe.id) return;
    media.dataset.recipe = recipe.id;
    media.replaceChildren();
    function placeholder() {
      const svg = document.createElementNS('http://www.w3.org/2000/svg', 'svg');
      svg.setAttribute('viewBox', '0 0 96 96');
      svg.setAttribute('aria-hidden', 'true');
      const path = document.createElementNS(svg.namespaceURI, 'path');
      path.setAttribute('d', recipe.glass === 'Martini'
        ? 'M16 17h64L48 53 16 17Zm32 36v28M29 81h38M25 27h46'
        : 'M22 23h52l-5 52H27l-5-52Zm3 15h46M33 48l13-4 4 15-13 4Zm19 5 12-3 3 13-12 3Z');
      svg.append(path);
      media.replaceChildren(svg);
      if (!recipe.id.startsWith('custom-')) {
        media.append(node('span', 'photo-pending', recipe.image ? 'Photo unavailable' : 'Photo pending'));
      }
    }
    if (recipe.image) {
      const photo = node('img');
      photo.src = recipe.image;
      photo.alt = recipe.name + ' photograph';
      if (recipe.image.startsWith('assets/recipes/')) photo.className = 'approved-recipe-photo';
      photo.width = 680;
      photo.height = 190;
      photo.addEventListener('error', () => {
        if (media.dataset.recipe === recipe.id) placeholder();
      });
      media.append(photo);
    } else {
      placeholder();
    }
  }

  function renderDetail() {
    setCopyConfirmation();
    const recipe = currentRecipe();
    if (!recipe) return;
    if (!$('manual-copy').hidden) {
      $('recipe-copy').value = App.recipeText(recipe, state.servings, state.unit);
    }
    const match = App.matchRecipe(recipe, state.inventory);
    renderMedia(recipe);
    $('recipe-title').textContent = recipe.name;
    $('favorite').setAttribute('aria-pressed', String(state.favorites.includes(recipe.id)));
    $('edit-recipe').hidden = !recipe.id.startsWith('custom-');
    $('recipe-meta').textContent = [recipe.glass, recipe.method].filter(Boolean).join(' · ');
    $('recipe-status').classList.toggle('ready', match.canMake);
    $('recipe-status').replaceChildren();
    if (match.canMake) $('recipe-status').append(checkIcon());
    $('recipe-status').append(document.createTextNode(match.canMake ? 'Can make' :
      App.canMakeWithSwaps(match, state.inventory) ? 'Can make with swaps' :
        `Missing ${match.missing.length} ${match.missing.length === 1 ? 'ingredient' : 'ingredients'}`));
    $('servings').textContent = String(state.servings);
    $('less').disabled = state.servings === 1;
    $('more').disabled = state.servings === 24;
    $('unit-oz').setAttribute('aria-pressed', String(state.unit === 'oz'));
    $('unit-ml').setAttribute('aria-pressed', String(state.unit === 'ml'));
    $('ingredients').replaceChildren();
    for (const item of recipe.ingredients) {
      const row = node('div', `ingredient-row${item.optional ? ' optional' : ''}`);
      const name = node('dt', '', item.name);
      if (match.missing.includes(item)) {
        name.append(' ', node('span', 'missing-label', 'Missing'));
        const swap = App.stockedSwap(item, state.inventory);
        if (swap) name.append(node('span', 'ingredient-note', `Try ${swap} to taste`));
      }
      if (item.optional) name.append(node('span', 'optional-label', ' · optional'));
      if (item.note) name.append(node('span', 'ingredient-note', item.note));
      row.append(name, node('dd', '', App.formatMeasure(item.amount, item.unit, state.servings, state.unit)));
      $('ingredients').append(row);
    }
    $('instructions').textContent = recipe.instructions;
    $('garnish').textContent = recipe.garnish ? `Garnish: ${recipe.garnish}.` : '';
    $('garnish').hidden = !recipe.garnish;
    const unlisted = match.missing.filter(item => !Object.hasOwn(state.shoppingRecipes, item.id)
      || !state.shoppingRecipes[item.id].includes(recipe.name));
    $('add-missing').disabled = unlisted.length === 0;
    $('add-missing').textContent = match.canMake ? 'No missing ingredients'
      : unlisted.length ? 'Add missing to list' : 'Missing items on list';
  }

  function render() {
    renderInventory();
    renderShopping();
    const count = renderRecipes();
    renderDetail();
    return count;
  }

  function updateInventoryVisibility() {
    $('inventory-controls').hidden = compact.matches && !inventoryExpanded;
    $('inventory-toggle').setAttribute('aria-expanded', String(!compact.matches || inventoryExpanded));
    $('inventory-toggle').textContent = inventoryExpanded ? 'Hide ingredients' : 'Show ingredients';
  }

  function updatePanelOrder() {
    const workspace = $('workspace');
    const bar = workspace.querySelector('.bar-panel');
    if (singleColumn.matches ? bar === workspace.lastElementChild : bar === workspace.firstElementChild) return;

    const focused = document.activeElement;
    if (singleColumn.matches) workspace.append(bar);
    else workspace.prepend(bar);
    if (bar.contains(focused)) focused.focus();
  }

  $('inventory-toggle').addEventListener('click', () => {
    inventoryExpanded = !inventoryExpanded;
    updateInventoryVisibility();
  });
  compact.addEventListener('change', updateInventoryVisibility);
  singleColumn.addEventListener('change', updatePanelOrder);
  $('back-to-recipes').addEventListener('click', () => {
    const selectedResult = $('recipes').querySelector('[aria-current="true"]');
    if (!selectedResult) return;
    selectedResult.focus({ preventScroll: true });
    selectedResult.scrollIntoView({ block: 'center', inline: 'nearest' });
  });
  $('search').addEventListener('input', event => {
    query = event.target.value;
    const count = renderRecipes();
    renderDetail();
    save();
    feedback(`${count} ${count === 1 ? 'recipe matches' : 'recipes match'} your search.`);
  });
  function setRecipeFilter(value) {
    filter = value;
    const count = render();
    save();
    feedback(`${count} ${count === 1 ? 'recipe' : 'recipes'} ${filter === 'can-make' ? 'you can make with your bar' : 'shown'}.`);
  }
  for (const [id, value] of [['all-filter', 'all'], ['ready-filter', 'can-make'], ['favorites-filter', 'favorites']]) {
    $(id).addEventListener('click', () => setRecipeFilter(value));
  }
  $('browse-drinks').addEventListener('click', () => {
    setRecipeFilter('all');
    $('all-filter').focus();
  });
  $('open-my-bar').addEventListener('click', () => {
    inventoryExpanded = true;
    updateInventoryVisibility();
    $(state.inventory.length ? 'stock-name' : 'starter-bar').focus();
  });
  $('clear-filters').addEventListener('click', () => {
    query = '';
    filter = 'all';
    $('search').value = '';
    render();
    save();
    $('search').focus();
    feedback('Search and filters cleared.');
  });
  for (const [id, delta] of [['less', -1], ['more', 1]]) {
    $(id).addEventListener('click', () => {
      const nextServings = Math.max(1, Math.min(24, state.servings + delta));
      if (nextServings !== state.servings) trackFeature('serving_scale');
      state.servings = nextServings;
      renderDetail();
      save();
      feedback(`Recipe scaled to ${state.servings} ${state.servings === 1 ? 'serving' : 'servings'}.`);
    });
  }
  for (const unit of ['oz', 'ml']) {
    $(`unit-${unit}`).addEventListener('click', () => {
      if (state.unit !== unit) trackFeature('unit_toggle');
      state.unit = unit;
      renderDetail();
      save();
      feedback(`Liquid measurements shown in ${unit === 'ml' ? 'milliliters' : 'ounces'}. Dashes and garnish units stay as written.`);
    });
  }
  $('add-missing').addEventListener('click', () => {
    const previousCount = state.shopping.length;
    state = App.addMissing(state, currentRecipe());
    render();
    save();
    const added = state.shopping.length - previousCount;
    if (added > 0) trackFeature('shopping_list_add');
    feedback(added
      ? `${added} missing ${added === 1 ? 'ingredient added' : 'ingredients added'} to your shopping list.`
      : 'Recipe noted on your shopping list.');
  });

  function fallbackCopy(text) {
    const textarea = node('textarea');
    textarea.value = text;
    textarea.setAttribute('aria-hidden', 'true');
    textarea.style.position = 'fixed';
    textarea.style.top = '-9999px';
    document.body.append(textarea);
    textarea.select();
    let copied = false;
    try { copied = document.execCommand('copy'); } catch (_) { /* Show manual copy below. */ }
    textarea.remove();
    return copied;
  }

  $('copy-shopping').addEventListener('click', async () => {
    const text = App.shoppingText(state);
    let copied = false;
    try {
      if (window.navigator.clipboard && window.isSecureContext) {
        await window.navigator.clipboard.writeText(text);
        copied = true;
      }
    } catch (_) { /* Some browsers require the legacy copy fallback. */ }
    if (App.shoppingText(state) !== text) return;
    if (!copied) {
      const focusedBeforeFallback = document.activeElement;
      copied = fallbackCopy(text);
      if (copied && focusedBeforeFallback && focusedBeforeFallback !== document.body &&
          document.activeElement === document.body) {
        focusedBeforeFallback.focus({ preventScroll: true });
      }
    }
    if (copied) {
      $('shopping-copy-fallback').hidden = true;
      feedback('Shopping list copied to clipboard.');
    } else {
      $('shopping-copy-fallback').hidden = false;
      $('shopping-copy-text').value = text;
      $('shopping-copy-text').focus();
      $('shopping-copy-text').select();
      feedback('Your browser blocked clipboard access. The shopping list text is selected for manual copying.');
    }
  });

  function setCopyConfirmation(message = '') {
    window.clearTimeout(copyFeedbackTimeout);
    const copied = Boolean(message);
    $('copy-label').textContent = copied ? 'Copied' : 'Copy recipe';
    $('copy-icon').toggleAttribute('hidden', copied);
    $('copied-icon').toggleAttribute('hidden', !copied);
    $('copy-feedback').textContent = message;
    copyFeedbackTimeout = message ? window.setTimeout(setCopyConfirmation, 3000) : undefined;
  }

  $('copy').addEventListener('click', async () => {
    const copy = $('copy');
    const restoreCopyFocus = document.activeElement === copy;
    const text = App.recipeText(currentRecipe(), state.servings, state.unit);
    setCopyConfirmation();
    $('feedback').textContent = '';
    copy.disabled = true;
    let copied = false;
    try {
      if (window.navigator.clipboard && window.isSecureContext) {
        await window.navigator.clipboard.writeText(text);
        copied = true;
      }
    } catch (_) { /* Some browsers require the legacy copy fallback. */ }
    let focusedBeforeFallback = null;
    if (!copied) {
      focusedBeforeFallback = document.activeElement;
      copied = fallbackCopy(text);
    }
    copy.disabled = false;
    if (copied && document.activeElement === document.body) {
      if (focusedBeforeFallback && focusedBeforeFallback !== document.body) {
        focusedBeforeFallback.focus({ preventScroll: true });
      } else if (restoreCopyFocus) {
        copy.focus({ preventScroll: true });
      }
    }
    if (copied) {
      $('manual-copy').hidden = true;
      const recipe = currentRecipe();
      if (recipe && App.recipeText(recipe, state.servings, state.unit) === text) {
        setCopyConfirmation(`${recipe.name} recipe copied to clipboard.`);
      }
    } else {
      $('manual-copy').hidden = false;
      $('recipe-copy').value = text;
      $('recipe-copy').focus();
      $('recipe-copy').select();
      feedback('Your browser blocked clipboard access. The recipe text is selected below; copy it using your browser or keyboard.');
    }
  });
  $('close-copy').addEventListener('click', () => {
    $('manual-copy').hidden = true;
    $('copy').focus();
  });

  $('inventory-search').addEventListener('input', event => {
    inventoryQuery = App.normalize(event.target.value);
    renderInventory();
  });

  $('starter-bar').addEventListener('click', () => {
    if (state.inventory.length) return;
    state.inventory = App.starterInventory.slice();
    trackFeature('my_bar_add');
    render();
    save();
    $('inventory-search').focus();
    feedback('Gin, Campari, and sweet vermouth stocked.');
  });

  for (const [form, field, destination] of [
    ['stock-form', 'stock-name', 'inventory'], ['shopping-form', 'shopping-name', 'shopping'],
  ]) {
    $(form).addEventListener('submit', event => {
      event.preventDefault();
      const input = $(field);
      const next = App.addIngredient(state, input.value, destination);
      if (next === state) {
        feedback('Enter an ingredient name with a letter or number.');
        return;
      }
      const name = input.value.trim();
      const previousCount = state[destination].length;
      state = next;
      if (state[destination].length > previousCount) {
        trackFeature(destination === 'inventory' ? 'my_bar_add' : 'shopping_list_add');
      }
      input.value = '';
      render();
      save();
      input.focus();
      feedback(name + (destination === 'inventory' ? ' stocked in My Bar.' : ' added to your shopping list.'));
    });
  }

  $('favorite').addEventListener('click', () => {
    const recipe = currentRecipe();
    const wasFavorite = state.favorites.includes(recipe.id);
    state.favorites = wasFavorite ? state.favorites.filter(id => id !== recipe.id) : [...state.favorites, recipe.id];
    render();
    save();
    if (wasFavorite && filter === 'favorites') $('favorites-filter').focus();
    feedback(recipe.name + (wasFavorite ? ' removed from favorites.' : ' saved to favorites.'));
  });

  const editor = $('recipe-dialog');
  const rows = $('editor-ingredients');
  const unitNames = { each: 'count', topUp: 'to top', ml: 'mL' };

  window.addEventListener('storage', event => {
    if (event.key !== storageKey && event.key !== null) return;
    let incoming;
    try {
      incoming = event.newValue ? App.validateState(JSON.parse(event.newValue)) : App.defaults();
    } catch (_) {
      return;
    }
    const selected = state.selected;
    state = incoming;
    if (App.resolveRecipe(selected, state.customRecipes)) state.selected = selected;
    render();
  });

  function editorField(labelText, input) {
    const label = node('label', '', labelText);
    label.append(input);
    return label;
  }

  function addEditorRow(line = {}) {
    const row = node('div', 'editor-line');
    const name = node('input');
    name.className = 'line-name';
    name.required = true;
    name.maxLength = 80;
    name.value = line.name || '';
    const amount = node('input');
    amount.className = 'line-amount';
    amount.type = 'number';
    amount.step = 'any';
    amount.min = '0.001';
    amount.max = '10000';
    amount.required = true;
    amount.value = line.amount || '';
    const unit = node('select', 'line-unit');
    for (const value of App.units) {
      const option = node('option', '', unitNames[value] || value);
      option.value = value;
      unit.append(option);
    }
    unit.value = line.unit || 'oz';
    const updateAmount = () => { amount.disabled = unit.value === 'topUp'; };
    unit.addEventListener('change', updateAmount);
    updateAmount();
    const optional = node('input', 'line-optional');
    optional.type = 'checkbox';
    optional.checked = line.optional === true;
    const note = node('input', 'line-note');
    note.value = line.note || '';
    note.maxLength = 120;
    const remove = node('button', 'text-button', 'Remove ingredient');
    remove.type = 'button';
    remove.addEventListener('click', () => {
      if (rows.children.length === 1) {
        $('editor-error').textContent = 'A recipe needs at least one ingredient.';
        return;
      }
      row.remove();
      $('editor-error').textContent = '';
      $('add-line').focus();
    });
    row.append(editorField('Ingredient', name), editorField('Amount', amount),
      editorField('Unit', unit), editorField('Optional', optional), editorField('Ingredient note', note), remove);
    rows.append(row);
    return name;
  }

  function openEditor(recipe) {
    if (!recipe && state.customRecipes.length >= App.maxCustomRecipes) {
      feedback('You’ve reached the limit of 250 custom recipes in this browser.');
      return;
    }
    editorID = recipe?.id || null;
    $('editor-title').textContent = editorID ? 'Edit recipe' : 'New recipe';
    $('editor-error').textContent = '';
    $('delete-recipe').hidden = !editorID;
    for (const key of ['name', 'instructions', 'glass', 'method', 'garnish']) $('editor-' + key).value = recipe?.[key] || '';
    rows.replaceChildren();
    for (const line of recipe?.ingredients || [{}]) addEditorRow(line);
    editor.showModal();
    $('editor-name').focus();
  }

  $('new-recipe').addEventListener('click', () => openEditor());
  $('edit-recipe').addEventListener('click', () => openEditor(currentRecipe()));
  $('add-line').addEventListener('click', () => {
    if (rows.children.length >= 40) {
      $('editor-error').textContent = 'A recipe supports up to 40 ingredients.';
      return;
    }
    addEditorRow().focus();
  });
  $('cancel-recipe').addEventListener('click', () => editor.close());
  $('recipe-form').addEventListener('submit', event => {
    event.preventDefault();
    const raw = { id: editorID || 'custom-' + crypto.randomUUID() };
    for (const key of ['name', 'instructions', 'glass', 'method', 'garnish']) raw[key] = $('editor-' + key).value;
    raw.ingredients = [...rows.children].map(row => ({
      name: row.querySelector('.line-name').value,
      amount: row.querySelector('.line-amount').valueAsNumber,
      unit: row.querySelector('.line-unit').value,
      optional: row.querySelector('.line-optional').checked,
      note: row.querySelector('.line-note').value,
    }));
    const recipe = App.validateRecipe(raw);
    if (!recipe) {
      $('editor-error').textContent = 'Check the recipe name, instructions, and each ingredient name and amount.';
      return;
    }
    const existing = state.customRecipes.findIndex(item => item.id === recipe.id);
    if (existing === -1 && state.customRecipes.length >= App.maxCustomRecipes) {
      $('editor-error').textContent = 'You’ve reached the limit of 250 custom recipes in this browser.';
      return;
    }
    if (existing === -1) state.customRecipes.push(recipe);
    else state.customRecipes[existing] = recipe;
    trackFeature('custom_recipe_save');
    state = App.validateState({ ...state, selected: recipe.id });
    query = '';
    filter = 'all';
    $('search').value = '';
    render();
    save();
    editor.close();
    $('recipe-title').focus();
    feedback(recipe.name + ' saved.');
  });
  $('delete-recipe').addEventListener('click', () => {
    const recipe = state.customRecipes.find(item => item.id === editorID);
    if (!recipe) {
      editor.close();
      $('new-recipe').focus();
      feedback('Recipe already deleted.');
      return;
    }
    if (!window.confirm('Delete ' + recipe.name + ' from your saved recipes?')) return;
    state = App.validateState({ ...state, customRecipes: state.customRecipes.filter(item => item.id !== editorID) });
    render();
    save();
    editor.close();
    $('new-recipe').focus();
    feedback(recipe.name + ' deleted.');
  });

  function showTimerControls(running) {
    $('timer-setup').hidden = running;
    $('timer-running').hidden = !running;
  }

  function stopTimer() {
    window.clearInterval(timerTick);
    timerEndsAt = 0;
    showTimerControls(false);
    $('timer-display').textContent = '';
    $('timer-complete').hidden = true;
    agentTimer?.countdown.remove();
    agentTimer?.stop.remove();
    agentTimer = null;
  }

  function startTimer(seconds) {
    stopTimer();
    trackFeature('timer_start');
    timerEndsAt = Date.now() + seconds * 1000;
    showTimerControls(true);
    timerTick = window.setInterval(updateTimer, 250);
    updateTimer();
  }

  const secondsLeft = () => Math.max(0, Math.ceil((timerEndsAt - Date.now()) / 1000));

  function updateTimer() {
    const seconds = secondsLeft();
    if (seconds > 0) {
      $('timer-display').textContent = Math.floor(seconds / 60) + ':' + String(seconds % 60).padStart(2, '0');
      if (agentTimer) agentTimer.countdown.textContent = $('timer-display').textContent;
      return;
    }
    const stopHadFocus = document.activeElement === $('timer-stop');
    const askedFor = agentTimer !== null;
    trackFeature('timer_complete');
    stopTimer();
    $('timer-complete').hidden = false;
    if (stopHadFocus) $('timer-start').focus({ preventScroll: true });
    feedback('Prep timer finished.');
    if (askedFor && assistantOpen) appendToLog(agentLine({ text: 'Time’s up.' }));
    if (typeof navigator.vibrate === 'function') navigator.vibrate(200);
  }

  $('timer-start').addEventListener('click', () => {
    const duration = $('timer-seconds');
    if (!duration.reportValidity() || !Number.isInteger(duration.valueAsNumber)) return;
    const startHadFocus = document.activeElement === $('timer-start');
    startTimer(duration.valueAsNumber);
    if (startHadFocus) $('timer-stop').focus();
    feedback('Prep timer started.');
  });
  $('timer-stop').addEventListener('click', () => {
    stopTimer();
    $('timer-start').focus();
    feedback('Prep timer stopped.');
  });

  const assistantDialog = $('assistant-dialog');
  const assistantLog = $('assistant-log');
  const assistantInput = $('assistant-input');
  let assistantTurns = [];
  const assistantOnlineOption = $('assistant-online-option');
  const assistantOnlineConsent = $('assistant-online-consent');
  const assistantOnlineStatus = $('assistant-online-status');
  const assistantSend = $('assistant-send');
  const challengeNotice = $('assistant-challenge-notice');
  const challengeWidget = $('assistant-challenge-widget');
  let challengeSitekey = null;
  let challenge = null;
  let turnstileApi = null;
  let sessionTimer = null;
  let assistantEpoch = 0;
  let assistantOpen = false;
  let onlineReady = false;
  let onlineConversationId = null;
  let capabilityController = null;
  let onlineTurn = null;
  const onlineSource = 'OmniAgent · online AI';
  const onlineFallback = 'OmniAgent unavailable; local answer instead.';
  const onlineOnlyGeneral = new Set(['unrecognized', 'substitution', 'scale', 'recipe']);
  // OmniAgent acting on this bar: a second, separate choice on top of online mode.
  const assistantAgentOption = $('assistant-agent-option');
  const assistantAgentConsent = $('assistant-agent-consent');
  const assistantStop = $('assistant-stop');
  const alwaysLocal = new Set(['unsupportedDietaryRequest', 'privacy']);
  const agentStarters = [
    'I have gin, Campari and sweet vermouth. What can I make?',
    'Show me a Margarita for 4',
    'Put what I’m missing for an Old Fashioned on my shopping list',
  ];
  let agentOffered = false;
  let agentProbe = null;
  let agent = null;
  let agentRun = null;
  let agentFailures = 0;
  let agentChosen = false; // Kept for this visit only, so reopening does not ask again.
  let sessionWaiter = null;
  let focusAfterClose = null;

  function agentMode() {
    return agentOffered && assistantOnlineConsent?.checked === true && assistantAgentConsent?.checked === true;
  }

  function settleSession(ready) {
    const waiter = sessionWaiter;
    sessionWaiter = null;
    waiter?.(ready);
  }

  // Once OmniAgent is on, the conversation takes the space of the explanations.
  function showAgentMode() {
    assistantDialog.classList.toggle('is-agent', agentMode());
  }

  // Ticks both choices again for a visitor who left OmniAgent on. Nothing is
  // sent, and the browser is not checked, until something is asked.
  function restoreAgentChoice() {
    if (!agentChosen || assistantAgentOption.hidden || agentMode()) return;
    assistantOnlineConsent.checked = true;
    assistantAgentConsent.checked = true;
    showAgentMode();
    if (!assistantTurns.length) renderAssistant();
  }

  function setOnlineOption(ready, sitekey = null, keepConsent = false) {
    onlineReady = ready === true;
    challengeSitekey = onlineReady ? null : sitekey;
    const available = onlineReady || Boolean(challengeSitekey);
    if (assistantOnlineOption) assistantOnlineOption.hidden = !available;
    if (challengeNotice) challengeNotice.hidden = !challengeSitekey;
    if (assistantOnlineConsent) {
      assistantOnlineConsent.disabled = !available;
      if (!keepConsent) assistantOnlineConsent.checked = false;
    }
    if (assistantAgentOption) {
      assistantAgentOption.hidden = !available || !agentOffered;
      if (!keepConsent || !available) assistantAgentConsent.checked = false;
      showAgentMode();
    }
  }

  function setOnlineBusy(busy, status = '') {
    if (assistantSend) assistantSend.disabled = busy;
    if (assistantOnlineStatus) assistantOnlineStatus.textContent = status;
  }

  const uuid = /^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;
  function newRandomId() {
    const id = window.crypto.randomUUID();
    if (!uuid.test(id)) throw new Error('Random ID unavailable');
    return id;
  }

  // Fetch only the fixed same-origin gateway. No internal bearer, provider,
  // account key or state is supplied. Abort and a deadline guard both fetch
  // and body reads (even if a response ignores abort).
  async function onlineJSON(controller, options, timeoutMs, maxBytes, path = '/api/bartender') {
    if (!['/api/bartender', '/api/bartender-session', '/api/bartender-agent'].includes(path)) return null;
    let timer, aborted;
    async function read() {
      const response = await window.fetch(path, {
        credentials: 'same-origin', mode: 'same-origin', redirect: 'error',
        cache: 'no-store', referrerPolicy: 'no-referrer',
        ...options, signal: controller.signal
      });
      if (response.status !== 200 || !/^application\/json(?:\s*;|$)/i.test(response.headers.get('content-type') || '')) return null;
      const announced = Number(response.headers.get('content-length') || 0);
      if (announced > maxBytes || !response.body?.getReader) return null;
      const reader = response.body.getReader();
      const decoder = new window.TextDecoder('utf-8', { fatal: true });
      let size = 0, text = '';
      try {
        while (true) {
          const chunk = await reader.read();
          if (chunk.done) break;
          size += chunk.value.byteLength;
          if (size > maxBytes) { void reader.cancel().catch(() => {}); return null; }
          text += decoder.decode(chunk.value, { stream: true });
        }
        text += decoder.decode();
        return JSON.parse(text);
      } finally {
        reader.releaseLock();
      }
    }
    try {
      return await Promise.race([
        read().catch(() => null),
        new Promise(resolve => {
          aborted = () => resolve(null);
          controller.signal.addEventListener('abort', aborted, { once: true });
          timer = window.setTimeout(() => controller.abort(), timeoutMs);
          if (controller.signal.aborted) aborted();
        })
      ]);
    } finally {
      if (aborted) controller.signal.removeEventListener('abort', aborted);
      window.clearTimeout(timer);
    }
  }

  function canUseNetwork() {
    return assistantOpen && assistantOnlineOption && assistantOnlineConsent &&
      window.isSecureContext === true && typeof window.fetch === 'function' &&
      typeof window.crypto?.randomUUID === 'function' &&
      typeof window.AbortController === 'function' && typeof window.TextDecoder === 'function' &&
      window.navigator?.onLine !== false;
  }

  async function probeAgent() {
    const epoch = assistantEpoch;
    if (!canUseNetwork() || !window.PourBarAgent || !assistantAgentOption) return;
    agentProbe = new window.AbortController();
    const reply = await onlineJSON(agentProbe, { method: 'GET', headers: { Accept: 'application/json' } }, 2000, 256, '/api/bartender-agent');
    if (epoch !== assistantEpoch || !assistantOpen) return;
    agentOffered = Boolean(reply) && Object.keys(reply).length === 1 && reply.agent === true;
    assistantAgentOption.hidden = !agentOffered || assistantOnlineOption.hidden;
    restoreAgentChoice();
  }

  async function probeOnlineCapability(issued = false, keepConsent = issued) {
    const epoch = assistantEpoch;
    if (!canUseNetwork()) return;
    const controller = new window.AbortController();
    capabilityController = controller;
    const reply = await onlineJSON(controller, { method: 'GET', headers: { Accept: 'application/json' } }, 2000, 256);
    if (epoch !== assistantEpoch || !assistantOpen || capabilityController !== controller || controller.signal.aborted) return;
    capabilityController = null;
    if (reply && Object.keys(reply).length === 2 && reply.enabled === true && reply.sessionReady === true) {
      setOnlineOption(true, null, keepConsent && assistantOnlineConsent.checked);
      scheduleSessionExpiry();
      return true;
    }
    if (!issued && reply && Object.keys(reply).length === 4 && reply.enabled === false &&
        reply.sessionReady === false && reply.challengeReady === true && typeof reply.sitekey === 'string' &&
        /^[A-Za-z0-9_-]{1,128}$/.test(reply.sitekey) && challengeWidget && challengeNotice) {
      setOnlineOption(false, reply.sitekey, keepConsent);
    }
    return false;
  }

  const challengeScript = 'https://challenges.cloudflare.com/turnstile/v0/api.js?render=explicit';

  function challengeCurrent(attempt) {
    return challenge === attempt && assistantOpen && attempt.epoch === assistantEpoch &&
      assistantOnlineConsent.checked === true;
  }

  function clearSessionTimer() {
    if (sessionTimer !== null) window.clearTimeout(sessionTimer);
    sessionTimer = null;
  }

  function scheduleSessionExpiry() {
    clearSessionTimer();
    const epoch = assistantEpoch;
    // The server is authoritative, including when a previous session expires
    // sooner. This client additionally closes its option after five minutes.
    sessionTimer = window.setTimeout(() => {
      if (epoch !== assistantEpoch || !assistantOpen) return;
      sessionTimer = null;
      if (agentMode()) {
        onlineReady = false; // The next request verifies the browser again.
        return;
      }
      setOnlineOption(false);
      if (onlineTurn) {
        const turn = onlineTurn;
        onlineTurn = null;
        turn.controller.abort();
        localReply(turn.question, true);
      }
      onlineConversationId = null;
      setOnlineBusy(false, 'Online session expired. Local assistant remains available.');
    }, 300000);
  }

  function stopChallenge() {
    const attempt = challenge;
    challenge = null; // Invalidate callbacks before removing the widget.
    if (attempt) {
      capabilityController?.abort();
      capabilityController = null;
      attempt.controller?.abort();
      window.clearTimeout(attempt.timer);
      attempt.script?.remove();
      if (attempt.widgetId != null) {
        try { attempt.api.remove(attempt.widgetId); } catch (_) { /* local cleanup below */ }
      }
    }
    if (challengeWidget) {
      challengeWidget.replaceChildren();
      challengeWidget.hidden = true;
    }
  }

  function failChallenge(attempt) {
    if (!challengeCurrent(attempt)) return;
    stopChallenge();
    setOnlineOption(false);
    setOnlineBusy(false, 'Online verification unavailable. Local assistant remains available.');
    settleSession(false);
  }

  async function issueSession(attempt, token) {
    if (!challengeCurrent(attempt) || attempt.submitted) return;
    if (typeof token !== 'string' || !token || token.length > 2048 || /\s/.test(token)) {
      failChallenge(attempt);
      return;
    }
    attempt.submitted = true; // single-use token, no retry
    attempt.controller = new window.AbortController();
    const reply = await onlineJSON(attempt.controller, { method: 'POST', headers: {
      Accept: 'application/json', 'Content-Type': 'application/json'
    }, body: JSON.stringify({ turnstileToken: token, consent: 'cloud-bartender-v1' }) }, 10000, 256,
    '/api/bartender-session');
    if (!challengeCurrent(attempt)) return;
    if (attempt.controller.signal.aborted || !reply || Object.keys(reply).length !== 1 || reply.sessionReady !== true) {
      failChallenge(attempt);
      return;
    }
    // Do not trust POST alone; the first-party cookie must pass a fresh
    // authoritative capability check. No JS reads or writes the cookie.
    const ready = await probeOnlineCapability(true);
    if (!challengeCurrent(attempt)) return;
    if (!ready) { failChallenge(attempt); return; }
    stopChallenge();
    setOnlineBusy(false, agentMode() ? 'OmniAgent is ready and can use your bar.' : 'Online mode is ready. Only general questions you submit will be sent.');
    settleSession(true);
  }

  function renderChallenge(attempt, api) {
    if (!challengeCurrent(attempt)) return;
    if (!api || typeof api.render !== 'function' || typeof api.remove !== 'function') {
      failChallenge(attempt);
      return;
    }
    attempt.api = api;
    try {
      const id = api.render(challengeWidget, {
        sitekey: attempt.sitekey, action: 'bartender_session',
        'response-field': false, retry: 'never', 'refresh-expired': 'never', 'refresh-timeout': 'never',
        callback: token => { void issueSession(attempt, token); },
        'error-callback': () => failChallenge(attempt),
        'expired-callback': () => failChallenge(attempt),
        'timeout-callback': () => failChallenge(attempt)
      });
      if (!challengeCurrent(attempt)) {
        if (id != null) api.remove(id);
        return;
      }
      attempt.widgetId = id;
      if (typeof id !== 'string' || !id) failChallenge(attempt);
    } catch (_) { failChallenge(attempt); }
  }

  function startChallenge() {
    if (!assistantOpen || !challengeSitekey || challenge || !assistantOnlineConsent.checked ||
        window.navigator?.onLine === false) return;
    const attempt = { epoch: assistantEpoch, sitekey: challengeSitekey, submitted: false };
    challenge = attempt;
    challengeWidget.hidden = false;
    setOnlineBusy(false, agentMode() ? 'Checking your browser, then OmniAgent can start.' : 'Verify your browser to use online mode. You can still ask locally.');
    // Keep local functionality usable even if the script/widget never loads.
    attempt.timer = window.setTimeout(() => failChallenge(attempt), 120000);
    if (turnstileApi) { renderChallenge(attempt, turnstileApi); return; }
    const script = document.createElement('script');
    attempt.script = script;
    script.src = challengeScript;
    script.async = true;
    script.referrerPolicy = 'no-referrer';
    script.addEventListener('load', () => {
      if (!challengeCurrent(attempt)) return;
      // The async script's load event is sufficient for explicit rendering.
      // Do not call ready(), which rejects async/defer script tags.
      const api = window.turnstile;
      if (typeof api?.render !== 'function' || typeof api.remove !== 'function') {
        failChallenge(attempt);
        return;
      }
      turnstileApi = api;
      renderChallenge(attempt, api);
    });
    script.addEventListener('error', () => failChallenge(attempt));
    document.head.append(script);
  }

  function canAskOnline(question) {
    return assistantOpen && onlineReady && assistantOnlineConsent?.checked === true &&
      window.navigator?.onLine !== false && question.length <= 500 &&
      onlineOnlyGeneral.has(Assistant.parseIntent(question).type);
  }


  function buildAssistantTurnNode(turn) {
    const item = node('div', 'assistant-turn assistant-turn-' + turn.kind);
    const bubble = node('div', 'assistant-bubble');
    const lines = turn.text.split('\n');
    for (let i = 0; i < lines.length; i += 1) {
      if (i > 0) bubble.append(document.createElement('br'));
      bubble.append(document.createTextNode(lines[i]));
    }
    item.append(bubble);
    if (turn.sourceNote) item.append(node('p', 'assistant-note', turn.sourceNote));
    if (turn.followUps && turn.followUps.length) {
      const prompts = node('div', 'assistant-prompts');
      for (const follow of turn.followUps) {
        const button = node('button', 'assistant-prompt', follow);
        button.type = 'button';
        button.addEventListener('click', () => askAssistant(follow));
        prompts.append(button);
      }
      item.append(prompts);
    }
    if (turn.drinks?.length) {
      const prompts = node('div', 'assistant-prompts');
      for (const drink of turn.drinks) prompts.append(actionButton('Open ' + drink, () => agent?.openDrink(drink), 'assistant-prompt'));
      item.append(prompts);
    }
    return item;
  }

  function actionButton(text, action, className = 'text-button') {
    const button = node('button', className, text);
    button.type = 'button';
    button.addEventListener('click', action);
    return button;
  }

  function appendToLog(element) {
    assistantLog.append(element);
    assistantLog.scrollTop += element.getBoundingClientRect().top - assistantLog.getBoundingClientRect().top;
  }

  // One line for something OmniAgent did, with the way to reverse it.
  function agentLine(item) {
    const line = node('div', 'assistant-action');
    const text = node('span', '', item.text);
    line.append(checkIcon(), text);
    if (item.undo) {
      const undo = actionButton('Undo', () => {
        item.undo();
        assistantInput.focus({ preventScroll: true });
      });
      undo.setAttribute('aria-label', 'Undo: ' + item.text);
      item.onUndo = () => {
        undo.remove();
        text.textContent = 'Undone: ' + item.text;
        line.classList.toggle('is-undone', true);
      };
      line.append(undo);
    }
    if (item.stop) {
      const countdown = node('span', 'assistant-countdown');
      countdown.setAttribute('aria-hidden', 'true');
      const stop = actionButton('Stop timer', () => {
        item.stop();
        assistantInput.focus({ preventScroll: true });
      });
      line.append(countdown, stop);
      agentTimer = { countdown, stop };
      updateTimer();
    }
    return line;
  }

  function agentRecipe(item) {
    const card = node('div', 'assistant-recipe');
    const servings = item.servings + (item.servings === 1 ? ' serving' : ' servings');
    const measures = node('ul');
    for (const measure of item.measures) measures.append(node('li', '', measure));
    card.append(node('h3', '', item.title), node('p', 'assistant-note', [servings, item.details].filter(Boolean).join(' · ')), measures,
      node('p', item.steps ? '' : 'assistant-note', item.steps || 'This recipe has measures only. Mixing steps aren’t included.'));
    if (item.garnish) card.append(node('p', 'assistant-note', 'Garnish: ' + item.garnish));
    if (item.missing.length) card.append(node('p', 'assistant-missing', 'Missing: ' + item.missing.join(', ')));
    card.append(actionButton('View recipe', () => closeAssistant($('recipe-title')), 'secondary'));
    return card;
  }

  // Resolves true only when the visitor presses the button that says so.
  function askVisitor({ text, yes }, signal) {
    return new Promise(resolve => {
      const box = node('div', 'assistant-confirm');
      box.setAttribute('role', 'group');
      box.setAttribute('aria-label', text);
      const buttons = node('div', 'assistant-confirm-actions');
      const finish = agreed => {
        signal.removeEventListener('abort', cancelled);
        buttons.remove();
        box.append(node('p', 'assistant-note', agreed ? 'You chose ' + yes + '.' : 'Cancelled.'));
        if (!signal.aborted) assistantInput.focus({ preventScroll: true });
        resolve(agreed);
      };
      const cancelled = () => finish(false);
      signal.addEventListener('abort', cancelled, { once: true });
      const cancel = actionButton('Cancel', cancelled, 'secondary');
      buttons.append(cancel, actionButton(yes, () => finish(true), 'primary'));
      box.append(node('p', '', text), buttons);
      appendToLog(box);
      assistantOnlineStatus.textContent = 'OmniAgent is waiting for you to choose.';
      cancel.focus({ preventScroll: true });
    });
  }

  function renderAssistant() {
    if (!assistantLog || !Assistant) return;
    assistantLog.replaceChildren();
    if (!assistantTurns.length) {
      const empty = node('div', 'assistant-empty');
      empty.append(...(agentMode() ? [
        node('h3', '', 'Ask OmniAgent to do it'),
        node('p', '', 'Tell it what you have, what you’re in the mood for, or what to change. It works on your bar while you watch.'),
      ] : [
        node('h3', '', 'Ask your bar'),
        node('p', '', 'An offline recipe helper for what you can make, ingredient stand-ins, and scaled measures. It uses recipes and My Bar in this browser.'),
      ]));
      const prompts = node('div', 'assistant-prompts');
      for (const question of agentMode() ? agentStarters : Assistant.STARTER_QUESTIONS) {
        const button = node('button', 'assistant-prompt', question);
        button.type = 'button';
        button.addEventListener('click', () => askAssistant(question));
        prompts.append(button);
      }
      empty.append(prompts);
      assistantLog.append(empty);
      return;
    }
    for (const turn of assistantTurns) {
      assistantLog.append(buildAssistantTurnNode(turn));
    }
    assistantLog.scrollTop = assistantLog.scrollHeight;
  }

  function appendUserTurn(question) {
    const wasEmpty = assistantTurns.length === 0;
    const turn = { kind: 'user', text: question };
    assistantTurns.push(turn);
    if (assistantLog) {
      if (wasEmpty) assistantLog.replaceChildren();
      assistantLog.append(buildAssistantTurnNode(turn));
    }
  }

  function appendAssistantReply(reply) {
    const assistantTurn = {
      kind: 'assistant', text: reply.text, sourceNote: reply.sourceNote, followUps: reply.followUps, drinks: reply.drinks,
    };
    assistantTurns.push(assistantTurn);
    if (assistantLog) appendToLog(buildAssistantTurnNode(assistantTurn));
    assistantInput?.focus({ preventScroll: true });
  }

  function localReply(question, fallback = false) {
    let reply;
    try {
      const intentType = Assistant.parseIntent(question).type;
      reply = Assistant.answer(question, state);
      trackFeature(intentType === 'unrecognized' ? 'assistant_turn_failure' : 'assistant_turn_success');
    } catch (error) {
      trackFeature('assistant_turn_failure');
      throw error;
    }
    if (fallback) reply = { ...reply, sourceNote: onlineFallback + ' ' + reply.sourceNote };
    appendAssistantReply(reply);
  }

  async function askOnline(question) {
    const epoch = assistantEpoch;
    let request;
    try {
      onlineConversationId ||= newRandomId();
      const requestId = newRandomId();
      request = { question, conversationId: onlineConversationId, requestId, requestDay: new Date().toISOString().slice(0, 10) };
    } catch (_) {
      setOnlineOption(false);
      localReply(question, true);
      return;
    }
    const controller = new window.AbortController();
    const turn = { controller, epoch, question };
    onlineTurn = turn;
    setOnlineBusy(true, 'Asking OmniAgent…');
    const result = await onlineJSON(controller, { method: 'POST', headers: {
      Accept: 'application/json', 'Content-Type': 'application/json'
    }, body: JSON.stringify(request) }, 10000, 32768);
    if (epoch !== assistantEpoch || !assistantOpen || onlineTurn !== turn) return;
    onlineTurn = null;
    setOnlineBusy(false);
    if (!controller.signal.aborted && result && Object.keys(result).length === 1 &&
        typeof result.answer === 'string' && result.answer.length <= 4000 && result.answer.trim()) {
      const answer = result.answer.replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f\u202a-\u202e\u2066-\u2069]/g, '').trim();
      if (answer) {
        trackFeature('assistant_turn_success');
        appendAssistantReply({ text: answer, sourceNote: onlineSource, followUps: [] });
        return;
      }
    }
    // Any unavailable/denied/malformed/timeout result falls back locally. Do
    // not retry a possibly charged request. Re-probe only on a fresh open.
    clearSessionTimer();
    setOnlineOption(false);
    localReply(question, true);
  }

  // A verified session, checking the browser again when the last one ended.
  function verifiedSession(signal) {
    if (onlineReady) return Promise.resolve(true);
    return new Promise(resolve => {
      sessionWaiter = resolve;
      signal.addEventListener('abort', () => { if (sessionWaiter === resolve) settleSession(false); }, { once: true });
      if (!challenge) void beginVerification();
    });
  }

  async function beginVerification() {
    if (!challengeSitekey && await probeOnlineCapability(false, true)) {
      settleSession(true);
      return;
    }
    startChallenge();
    if (!challenge) settleSession(false);
  }

  async function sendAgentTurn(turn, signal) {
    const post = async () => {
      if (!await verifiedSession(signal)) return null;
      const controller = new window.AbortController();
      const stop = () => controller.abort();
      signal.addEventListener('abort', stop, { once: true });
      try {
        return await onlineJSON(controller, { method: 'POST', headers: {
          Accept: 'application/json', 'Content-Type': 'application/json'
        }, body: JSON.stringify({
          consent: 'bar-agent-v1', requestId: newRandomId(), requestDay: new Date().toISOString().slice(0, 10), turn,
        }) }, 20000, 65536, '/api/bartender-agent');
      } finally {
        signal.removeEventListener('abort', stop);
      }
    };
    const reply = await post();
    if (reply || signal.aborted) return reply;
    // A session can end sooner than this page expects. Only then verify and
    // send once more, as a new request; any other failure is not retried.
    const stillVerified = await probeOnlineCapability(false, true);
    if (stillVerified || !challengeSitekey || signal.aborted) return null;
    return post();
  }

  const agentHost = {
    getState: () => state,
    setState: next => {
      state = next;
      render();
      save();
    },
    timer: { secondsLeft, start: startTimer, stop: stopTimer },
    confirm: askVisitor,
    show: item => appendToLog(item.type === 'recipe' ? agentRecipe(item) : agentLine(item)),
    status: text => { assistantOnlineStatus.textContent = text; },
    send: sendAgentTurn,
  };

  function setAgentBusy(busy) {
    if (assistantSend) assistantSend.hidden = busy;
    if (assistantStop) assistantStop.hidden = !busy;
  }

  async function askAgent(question) {
    const run = { controller: new window.AbortController() };
    agentRun = run;
    setAgentBusy(true);
    agent ||= window.PourBarAgent.createAgent(agentHost);
    let outcome;
    try {
      outcome = await agent.ask(question, run.controller.signal);
    } catch (_) {
      outcome = { failed: true };
    }
    if (agentRun !== run) return; // The dialog was closed.
    agentRun = null;
    setAgentBusy(false);
    setOnlineBusy(false);
    if (outcome.stopped) {
      appendAssistantReply({ text: outcome.changed ? 'Stopped. The change above is saved.' : 'Stopped. Nothing was changed.', followUps: [] });
      return;
    }
    if (!outcome.failed) {
      agentFailures = 0;
      trackFeature('assistant_turn_success');
      appendAssistantReply({
        text: outcome.text, drinks: outcome.drinks, followUps: [],
        sourceNote: onlineSource + (outcome.unconfirmed ? ' · Nothing in your bar was changed.' : ''),
      });
      return;
    }
    agentFailures += 1;
    if (outcome.changed) {
      trackFeature('assistant_turn_failure');
      appendAssistantReply({ text: 'The change above is saved, but OmniAgent stopped before it could finish its answer.', sourceNote: onlineSource, followUps: [] });
    } else {
      localReply(question, true);
    }
    if (agentFailures > 1) {
      clearSessionTimer();
      setOnlineOption(false);
      setOnlineBusy(false, 'OmniAgent is unavailable right now. Local assistant remains available.');
    }
  }

  function askAssistant(rawQuestion) {
    if (!Assistant || onlineTurn || agentRun) return;
    const question = String(rawQuestion || '').trim();
    if (!question) return;
    if (assistantInput) assistantInput.value = '';
    appendUserTurn(question);
    if (agentMode()) {
      if (alwaysLocal.has(Assistant.parseIntent(question).type)) localReply(question);
      else void askAgent(question);
      return;
    }
    if (canAskOnline(question)) {
      void askOnline(question);
      return;
    }
    localReply(question, onlineReady && assistantOnlineConsent?.checked === true && onlineOnlyGeneral.has(Assistant.parseIntent(question).type));
  }

  function clearAssistant() {
    assistantEpoch += 1;
    assistantOpen = false;
    capabilityController?.abort();
    capabilityController = null;
    stopChallenge();
    clearSessionTimer();
    onlineTurn?.controller.abort();
    onlineTurn = null;
    onlineConversationId = null;
    agentProbe?.abort();
    agentOffered = false;
    agentFailures = 0;
    const run = agentRun;
    agentRun = null;
    agent = null;
    run?.controller.abort();
    settleSession(false);
    setAgentBusy(false);
    setOnlineOption(false);
    setOnlineBusy(false);
    assistantTurns = [];
    if (assistantInput) assistantInput.value = '';
    renderAssistant();
  }

  function onlineConsentChanged() {
    if (assistantOnlineConsent.checked) {
      if (!onlineReady && challengeSitekey) startChallenge();
      return;
    }
    if (assistantAgentConsent?.checked) {
      assistantAgentConsent.checked = false;
      agentConsentChanged();
    }
    if (challenge) {
      capabilityController?.abort();
      capabilityController = null;
      stopChallenge();
      setOnlineOption(false);
      setOnlineBusy(false, 'Online verification cancelled. Local assistant remains available.');
    }
    if (!onlineTurn) return;
    // Turning off consent cancels local waiting (it cannot unsend a request
    // that already reached the service). Keep the question answered locally.
    const turn = onlineTurn;
    onlineTurn = null;
    turn.controller.abort();
    setOnlineBusy(false);
    localReply(turn.question, true);
  }

  function agentConsentChanged() {
    agentChosen = assistantAgentConsent.checked;
    if (!agentChosen) {
      agentRun?.controller.abort();
      if (!onlineReady && !challenge) {
        // Without a session the first choice alone would do nothing.
        assistantOnlineConsent.checked = false;
        if (!challengeSitekey) {
          setOnlineOption(false);
          setOnlineBusy(false, 'Online session expired. Local assistant remains available.');
        }
      }
    } else if (!assistantOnlineConsent.checked) {
      assistantOnlineConsent.checked = true;
      onlineConsentChanged();
    }
    showAgentMode();
    if (!assistantTurns.length) renderAssistant();
  }

  function closeAssistant(focusTarget = null) {
    focusAfterClose = focusTarget;
    clearAssistant();
    if (typeof assistantDialog.close === 'function') assistantDialog.close();
    else {
      assistantDialog.removeAttribute?.('open');
      $('open-assistant')?.focus();
    }
    focusTarget?.focus();
  }

  assistantOnlineConsent?.addEventListener('change', onlineConsentChanged);
  assistantAgentConsent?.addEventListener('change', agentConsentChanged);
  assistantStop?.addEventListener('click', () => agentRun?.controller.abort());

  if (assistantDialog && Assistant) {
    $('open-assistant')?.addEventListener('click', () => {
      trackFeature('assistant_open');
      clearAssistant();
      assistantOpen = true;
      renderAssistant();
      if (typeof assistantDialog.showModal === 'function') assistantDialog.showModal();
      else assistantDialog.setAttribute('open', '');
      assistantInput?.focus();
      void probeOnlineCapability().then(restoreAgentChoice);
      void probeAgent();
    });
    $('close-assistant')?.addEventListener('click', () => closeAssistant());
    assistantDialog.addEventListener('cancel', clearAssistant);
    assistantDialog.addEventListener('close', () => {
      if (assistantDialog.open === true) return;
      clearAssistant();
      (focusAfterClose || $('open-assistant'))?.focus();
      focusAfterClose = null;
    });
    $('assistant-form')?.addEventListener('submit', event => {
      event.preventDefault();
      askAssistant(assistantInput?.value || '');
    });
  }

  const resetDialog = $('reset-dialog');
  function reset() {
    state = App.defaults();
    query = '';
    inventoryQuery = '';
    filter = 'all';
    $('search').value = '';
    $('inventory-search').value = '';
    $('manual-copy').hidden = true;
    clearAssistant();
    stopTimer();
    try { window.localStorage.removeItem(storageKey); } catch (_) { storageAvailable = false; }
    render();
    storageNote();
    feedback('PourSTL Web data cleared.');
  }
  $('reset').addEventListener('click', () => {
    if (typeof resetDialog.showModal === 'function') {
      resetDialog.showModal();
      $('cancel-reset').focus();
    } else if (window.confirm('Clear your PourSTL Web data from this browser?')) {
      reset();
    }
  });
  $('cancel-reset').addEventListener('click', () => resetDialog.close());
  $('confirm-reset').addEventListener('click', () => {
    reset();
    resetDialog.close();
  });
  resetDialog.addEventListener('close', () => $('reset').focus());

  // The iPhone app shares /try?recipe=negroni links. Only built-in recipes have one.
  const linkedRecipe = App.resolveRecipe(new URLSearchParams(window.location.search).get('recipe'));
  if (linkedRecipe) state.selected = linkedRecipe.id;
  render();
  storageNote();
  updateInventoryVisibility();
  updatePanelOrder();
  $('workspace').hidden = false;
  if (linkedRecipe && singleColumn.matches) {
    $('recipe-title').focus({ preventScroll: true });
    document.querySelector('.detail-panel').scrollIntoView({ block: 'start' });
  }
  document.addEventListener('visibilitychange', trackAppOpen);
  trackAppOpen();
  if ('serviceWorker' in navigator) {
    navigator.serviceWorker.register('/web-app-worker.js', { scope: '/try' }).catch(() => {});
  }
})();
