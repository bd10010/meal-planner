import '../../domain/recipes/ingredient_text.dart';
import '../../domain/recipes/recipe_draft.dart';
import '../../domain/recipes/recipe_enums.dart';
import '../db/tables.dart' show newId;
import '../repositories/recipe_repository.dart';
import '../repositories/tag_repository.dart';

/// Adds the sample recipes whose names aren't in the library yet (D-027:
/// not as samples, nor as the owner's own recipes) and returns how many
/// were added. Tags are looked up by name, and created if
/// missing. Samples are saved as [RecipeSource.sample], so they can be
/// removed all at once (D-021).
Future<int> loadSampleRecipes(
  RecipeRepository recipes,
  TagRepository tags,
) async {
  final ids = <String, String>{};
  Future<String> tagId(TagKind kind, String name) async =>
      ids['${kind.name}/$name'] ??= (await tags.addTag(kind, name)).id;

  var added = 0;
  // The library shows the newest first, so save the list backwards to show
  // it in this order.
  for (final s in sampleRecipes.reversed) {
    if (await recipes.sameNameAs(s.title) != null) continue;
    final variants = [
      for (final v in s.variants)
        VariantDraft(
          id: newId(),
          name: v.name,
          methodTagId: await tagId(TagKind.method, v.name),
          prepMinutes: v.prep,
          cookMinutes: v.cook,
          totalMinutes: v.total,
        ),
    ];
    final variantIds = {for (final v in variants) v.name: v.id};
    await recipes.saveRecipe(
      RecipeDraft(
        title: s.title,
        description: s.description,
        servings: s.servings,
        prepMinutes: s.prep,
        cookMinutes: s.cook,
        totalMinutes: s.total,
        effort: s.effort,
        leadTimeMinutes: s.leadTimeMinutes,
        advancePrepNotes: s.advancePrep,
        fridgeDays: s.fridgeDays,
        freezerDays: s.freezerDays,
        freezeInstructions: s.freezeHow,
        reheatInstructions: s.reheatHow,
        costPerServingCents: s.costCents,
        notes: s.notes,
        sourceType: RecipeSource.sample,
        tagIds: {
          for (final n in s.cuisine) await tagId(TagKind.cuisine, n),
          for (final n in s.method) await tagId(TagKind.method, n),
          for (final v in variants) v.methodTagId!,
          for (final n in s.meal) await tagId(TagKind.mealType, n),
          for (final n in s.course) await tagId(TagKind.course, n),
          for (final n in s.diet) await tagId(TagKind.diet, n),
        },
        variants: variants,
        steps: [
          for (final step in s.steps)
            StepDraft(
              id: newId(),
              text: step.text,
              timerSeconds: step.minutes == null ? null : step.minutes! * 60,
              variantId: step.only == null ? null : variantIds[step.only]!,
            ),
        ],
        ingredients: ingredientDraftsFromText(s.ingredients, newId: newId),
        tools: s.tools,
      ),
    );
    added++;
  }
  return added;
}

/// A built-in recipe. Tags are by name; a variant's name is also its
/// method tag.
class SampleRecipe {
  const SampleRecipe({
    required this.title,
    required this.description,
    this.cuisine = const [],
    this.method = const [],
    this.meal = const [],
    this.course = const [],
    this.diet = const [],
    required this.servings,
    this.prep,
    this.cook,
    this.total,
    required this.effort,
    required this.ingredients,
    required this.steps,
    this.variants = const [],
    this.leadTimeMinutes,
    this.advancePrep,
    this.fridgeDays,
    this.freezerDays,
    this.freezeHow,
    this.reheatHow,
    this.costCents,
    this.tools = const [],
    this.notes,
  });

  final String title;
  final String description;
  final List<String> cuisine;
  final List<String> method;
  final List<String> meal;
  final List<String> course;
  final List<String> diet;
  final int servings;
  final int? prep;

  /// For a recipe with variants: the first variant's, so the library card
  /// and the time filter show a real total.
  final int? cook;
  final int? total;
  final Effort effort;

  /// As typed in the editor: one per line, "Group:" headings.
  final String ingredients;
  final List<SampleStep> steps;
  final List<SampleVariant> variants;
  final int? leadTimeMinutes;
  final String? advancePrep;
  final int? fridgeDays;
  final int? freezerDays;
  final String? freezeHow;
  final String? reheatHow;
  final int? costCents;
  final List<String> tools;
  final String? notes;
}

class SampleVariant {
  const SampleVariant(this.name, {this.prep, this.cook, this.total});

  final String name;
  final int? prep;
  final int? cook;
  final int? total;
}

class SampleStep {
  const SampleStep(this.text, {this.minutes, this.only});

  final String text;

  /// Timer length.
  final int? minutes;

  /// The variant (by name) this step belongs to; null = every variant.
  final String? only;
}

typedef _S = SampleStep;

const sampleRecipes = <SampleRecipe>[
  SampleRecipe(
    title: 'Spaghetti aglio e olio',
    description: 'Garlic, olive oil and chili: dinner from the pantry.',
    cuisine: ['Italian'],
    method: ['Stovetop'],
    meal: ['Dinner'],
    course: ['Main'],
    diet: ['Vegetarian'],
    servings: 2,
    prep: 5,
    cook: 15,
    effort: Effort.easy,
    costCents: 120,
    fridgeDays: 3,
    ingredients: '''
200 g spaghetti
5 tbsp olive oil
6 cloves garlic, thinly sliced
1/2 tsp red pepper flakes
1 handful parsley, chopped
1/4 cup grated parmesan, optional
salt''',
    steps: [
      _S(
        'Bring a large pot of salted water to a boil and cook the spaghetti '
        'until al dente.',
        minutes: 9,
      ),
      _S(
        'Meanwhile, warm the olive oil in a large pan over low heat. Add the '
        'garlic and cook gently until pale golden, about 3 minutes.',
        minutes: 3,
      ),
      _S('Stir in the red pepper flakes, then turn off the heat.'),
      _S(
        'Save 1/2 cup of the pasta water, then drain the spaghetti and add '
        'it to the pan with a splash of the water.',
      ),
      _S(
        'Toss over medium heat until glossy, adding more water if it looks '
        'dry. Season with salt, add the parsley and parmesan, and serve.',
      ),
    ],
  ),
  SampleRecipe(
    title: 'Chicken fried rice',
    description: 'The best use for leftover rice.',
    cuisine: ['Chinese'],
    method: ['Stovetop'],
    meal: ['Lunch', 'Dinner'],
    course: ['Main'],
    diet: ['Dairy-free'],
    servings: 3,
    prep: 10,
    cook: 15,
    effort: Effort.easy,
    costCents: 220,
    fridgeDays: 3,
    freezerDays: 30,
    notes:
        'Day-old rice from the fridge works best: fresh rice turns mushy '
        'and clumps.',
    ingredients: '''
3 cups cooked rice, cold
2 chicken breasts, diced
2 eggs
1 cup frozen peas and carrots
3 green onions, sliced
2 cloves garlic, minced
3 tbsp soy sauce
1 tsp sesame oil
2 tbsp vegetable oil''',
    steps: [
      _S(
        'Heat 1 tbsp of the oil in a large pan or wok over high heat. Cook '
        'the chicken until browned and cooked through, then move it to a '
        'plate.',
        minutes: 6,
      ),
      _S('Scramble the eggs in the same pan, then add them to the chicken.'),
      _S(
        'Add the rest of the oil, the garlic and the peas and carrots. '
        'Stir-fry for 2 minutes.',
        minutes: 2,
      ),
      _S(
        'Add the rice and spread it out. Let it sit for a minute to crisp, '
        'then stir. Repeat a few times.',
        minutes: 4,
      ),
      _S(
        'Return the chicken and eggs, add the soy sauce and sesame oil, and '
        'toss. Top with the green onions.',
      ),
    ],
  ),
  SampleRecipe(
    title: 'Overnight oats',
    description: 'Mix it the night before; breakfast is ready when you wake.',
    cuisine: ['American'],
    method: ['No-cook'],
    meal: ['Breakfast'],
    diet: ['Vegetarian', 'Meal prep'],
    servings: 1,
    prep: 5,
    effort: Effort.easy,
    costCents: 90,
    fridgeDays: 3,
    leadTimeMinutes: 480,
    advancePrep: 'Mix everything in a jar the night before and refrigerate.',
    ingredients: '''
1/2 cup rolled oats
1/2 cup milk
1/4 cup Greek yogurt
1 tbsp chia seeds, optional
1 tbsp honey
1/2 cup berries''',
    steps: [
      _S(
        'Stir the oats, milk, yogurt, chia seeds and honey together in a jar.',
      ),
      _S('Cover and refrigerate overnight, or at least 6 hours.'),
      _S(
        "In the morning, stir, add a splash of milk if it's too thick, and "
        'top with the berries.',
      ),
    ],
  ),
  SampleRecipe(
    title: 'Scrambled eggs on toast',
    description: 'Soft, creamy eggs in under 10 minutes.',
    cuisine: ['British'],
    method: ['Stovetop'],
    meal: ['Breakfast'],
    diet: ['Vegetarian', 'High-protein'],
    servings: 1,
    prep: 2,
    cook: 5,
    effort: Effort.easy,
    costCents: 80,
    ingredients: '''
3 eggs
1 tbsp butter
1 tbsp milk
2 slices bread
salt and pepper
chives, chopped, optional''',
    steps: [
      _S('Whisk the eggs with the milk and a pinch of salt.'),
      _S('Toast the bread.'),
      _S(
        'Melt the butter in a nonstick pan over low heat. Add the eggs and '
        'stir slowly with a spatula until just set but still soft.',
        minutes: 4,
      ),
      _S('Pile onto the toast and finish with pepper and chives.'),
    ],
  ),
  SampleRecipe(
    title: 'Chicken tikka masala',
    description: 'Marinated chicken in a creamy spiced tomato sauce.',
    cuisine: ['Indian'],
    method: ['Stovetop'],
    meal: ['Dinner'],
    course: ['Main'],
    diet: ['Gluten-free'],
    servings: 4,
    prep: 20,
    cook: 35,
    effort: Effort.medium,
    costCents: 300,
    leadTimeMinutes: 720,
    advancePrep:
        'Marinate the chicken in the fridge: at least 4 hours, overnight is '
        'best.',
    fridgeDays: 3,
    freezerDays: 90,
    freezeHow: 'Cool, then freeze in portions without the rice.',
    reheatHow: 'Thaw overnight in the fridge, then warm in a pan.',
    ingredients: '''
Marinade:
1.5 lb boneless chicken thighs, cut into bite-size pieces
1/2 cup plain yogurt
1 tbsp lemon juice
2 tsp garam masala
1 tsp ground cumin
1 tsp salt

Sauce:
2 tbsp butter
1 onion, finely chopped
4 cloves garlic, minced
1 tbsp grated ginger
2 tsp garam masala
1 tsp paprika
1 can crushed tomatoes
3/4 cup heavy cream
cilantro, to serve''',
    steps: [
      _S(
        'Mix the chicken with the yogurt, lemon juice, garam masala, cumin '
        'and salt. Cover and refrigerate for at least 4 hours, or overnight.',
      ),
      _S(
        'Heat a large pan over medium-high heat and brown the chicken in '
        "batches. It doesn't need to cook through. Set aside.",
        minutes: 5,
      ),
      _S(
        'Lower the heat to medium. Melt the butter and cook the onion until '
        'soft.',
        minutes: 8,
      ),
      _S(
        'Add the garlic, ginger, garam masala and paprika; stir for 1 minute.',
      ),
      _S('Add the tomatoes and simmer for 10 minutes.', minutes: 10),
      _S(
        'Stir in the cream and the chicken and simmer until the chicken is '
        'cooked through. Top with cilantro; serve with rice or naan.',
        minutes: 10,
      ),
    ],
  ),
  SampleRecipe(
    title: 'Beef tacos',
    description: 'Weeknight ground beef tacos with all the toppings.',
    cuisine: ['Mexican', 'Tex-Mex'],
    method: ['Stovetop'],
    meal: ['Dinner'],
    course: ['Main'],
    servings: 4,
    prep: 10,
    cook: 15,
    effort: Effort.easy,
    costCents: 250,
    fridgeDays: 3,
    freezerDays: 90,
    freezeHow: 'Freeze the cooked beef only.',
    ingredients: '''
1 lb ground beef
1 onion, diced
2 cloves garlic, minced
1 tbsp chili powder
1 tsp ground cumin
1/2 tsp smoked paprika
1/2 cup tomato sauce
8 small tortillas

Toppings:
1 cup shredded lettuce
1 cup shredded cheddar
1 tomato, diced
1/2 cup sour cream
1 lime, cut into wedges''',
    steps: [
      _S(
        'Brown the beef with the onion in a large pan over medium-high heat, '
        'breaking it up. Drain off extra fat.',
        minutes: 8,
      ),
      _S('Add the garlic, chili powder, cumin and paprika; stir for 1 minute.'),
      _S(
        'Stir in the tomato sauce and simmer until thick. Season with salt.',
        minutes: 5,
      ),
      _S('Warm the tortillas in a dry pan or the microwave.'),
      _S('Fill the tortillas with the beef and your toppings.'),
    ],
  ),
  SampleRecipe(
    title: 'Sheet pan chicken and vegetables',
    description: 'Crispy chicken and roast vegetables, almost no washing up.',
    cuisine: ['American'],
    method: ['Sheet pan'],
    meal: ['Dinner'],
    course: ['Main'],
    diet: ['Gluten-free', 'High-protein'],
    servings: 4,
    prep: 15,
    cook: 35,
    effort: Effort.easy,
    costCents: 280,
    fridgeDays: 3,
    variants: [
      SampleVariant('Oven', cook: 35),
      SampleVariant('Air fryer', cook: 25),
    ],
    ingredients: '''
8 bone-in chicken thighs
1 lb baby potatoes, halved
2 bell peppers, cut into chunks
1 red onion, cut into wedges
3 tbsp olive oil
2 tsp smoked paprika
1 tsp garlic powder
1 tsp dried oregano
1 tsp salt''',
    steps: [
      _S('Heat the oven to 425°F (220°C).', only: 'Oven'),
      _S('Heat the air fryer to 400°F (200°C).', only: 'Air fryer'),
      _S(
        'Toss the potatoes, peppers and onion with 2 tbsp of the oil and '
        'half the spices.',
      ),
      _S('Rub the chicken with the rest of the oil and spices.'),
      _S(
        'Spread everything on a sheet pan, chicken skin side up. Roast until '
        'the chicken is golden and 175°F (80°C) inside.',
        minutes: 35,
        only: 'Oven',
      ),
      _S(
        'Cook in batches, chicken skin side up with the vegetables around '
        'it, until the chicken is 175°F (80°C) inside. Shake the vegetables '
        'halfway.',
        minutes: 25,
        only: 'Air fryer',
      ),
      _S('Rest for 5 minutes before serving.', minutes: 5),
    ],
  ),
  SampleRecipe(
    title: 'Honey garlic salmon',
    description: 'Salmon fillets with a sticky lemon-garlic glaze.',
    cuisine: ['American'],
    meal: ['Dinner'],
    course: ['Main'],
    diet: ['Gluten-free', 'High-protein', 'Low-carb'],
    servings: 2,
    prep: 5,
    cook: 12,
    effort: Effort.easy,
    costCents: 450,
    fridgeDays: 2,
    leadTimeMinutes: 720,
    advancePrep:
        'If the salmon is frozen, move it from the freezer to the fridge the '
        'night before.',
    variants: [
      SampleVariant('Oven', cook: 12),
      SampleVariant('Air fryer', cook: 9),
    ],
    ingredients: '''
2 salmon fillets
1 tbsp olive oil
2 cloves garlic, minced
1 tbsp honey
1/2 lemon, juiced
1/2 tsp salt
1/4 tsp black pepper''',
    steps: [
      _S(
        'Heat the oven to 400°F (200°C) and line a baking tray.',
        only: 'Oven',
      ),
      _S('Heat the air fryer to 390°F (200°C).', only: 'Air fryer'),
      _S(
        'Pat the salmon dry. Mix the oil, garlic, honey, lemon juice, salt '
        'and pepper and brush it over the fillets.',
      ),
      _S(
        'Bake until the salmon flakes easily, 12 to 15 minutes.',
        minutes: 12,
        only: 'Oven',
      ),
      _S(
        'Air fry skin side down until the salmon flakes easily, 8 to 10 '
        'minutes.',
        minutes: 9,
        only: 'Air fryer',
      ),
    ],
  ),
  SampleRecipe(
    title: 'Crispy roast potatoes',
    description: 'Golden, crunchy potatoes to go with anything.',
    cuisine: ['British'],
    meal: ['Dinner'],
    course: ['Side'],
    diet: ['Vegan', 'Gluten-free'],
    servings: 4,
    prep: 10,
    cook: 45,
    effort: Effort.easy,
    costCents: 60,
    fridgeDays: 3,
    variants: [
      SampleVariant('Oven', cook: 45),
      SampleVariant('Air fryer', cook: 25),
    ],
    ingredients: '''
2 lb russet potatoes, peeled and cut into chunks
3 tbsp olive oil
1 tsp salt
1/2 tsp garlic powder
2 sprigs rosemary, optional''',
    steps: [
      _S(
        'Heat the oven to 425°F (220°C) with the oil in a roasting pan.',
        only: 'Oven',
      ),
      _S(
        'Boil the potatoes in salted water, then drain and shake them in the '
        'pot to rough up the edges.',
        minutes: 8,
      ),
      _S(
        'Tip the potatoes into the hot oil, turn to coat, and season with the '
        'salt, garlic powder and rosemary. Roast until deep golden, turning '
        'halfway.',
        minutes: 45,
        only: 'Oven',
      ),
      _S(
        'Toss the potatoes with the oil, salt, garlic powder and rosemary. '
        'Air fry at 400°F (200°C) until crisp, shaking every 8 minutes.',
        minutes: 22,
        only: 'Air fryer',
      ),
    ],
  ),
  SampleRecipe(
    title: 'Greek salad',
    description: 'Crunchy, salty and fresh. No cooking.',
    cuisine: ['Greek'],
    method: ['No-cook'],
    meal: ['Lunch'],
    course: ['Salad'],
    diet: ['Vegetarian', 'Gluten-free'],
    servings: 2,
    prep: 10,
    effort: Effort.easy,
    costCents: 230,
    fridgeDays: 1,
    ingredients: '''
2 tomatoes, cut into wedges
1 cucumber, sliced
1/2 red onion, thinly sliced
1 green bell pepper, sliced
1/2 cup kalamata olives
4 oz feta cheese
3 tbsp olive oil
1 tbsp red wine vinegar
1 tsp dried oregano
salt and pepper''',
    steps: [
      _S('Put the tomatoes, cucumber, onion, pepper and olives in a bowl.'),
      _S(
        'Whisk the olive oil, vinegar and oregano with a pinch of salt and '
        'pepper and pour it over.',
      ),
      _S('Top with the feta, in a slab or crumbled, and serve.'),
    ],
  ),
  SampleRecipe(
    title: 'Red lentil soup',
    description: 'Hearty, cheap and freezes well. Plenty for lunches.',
    cuisine: ['Middle Eastern'],
    method: ['Stovetop', 'One-pot'],
    meal: ['Lunch', 'Dinner'],
    course: ['Soup'],
    diet: ['Vegan', 'Gluten-free', 'Meal prep'],
    servings: 6,
    prep: 10,
    cook: 35,
    effort: Effort.easy,
    costCents: 90,
    fridgeDays: 4,
    freezerDays: 90,
    freezeHow: 'Cool completely and freeze in single portions.',
    reheatHow: 'Warm in a pot or the microwave with a little water.',
    ingredients: '''
2 tbsp olive oil
1 onion, chopped
2 carrots, diced
3 cloves garlic, minced
1 tbsp ground cumin
1 tsp smoked paprika
1.5 cups red lentils, rinsed
1 can diced tomatoes
6 cups vegetable broth
1 lemon, juiced
salt''',
    steps: [
      _S(
        'Heat the oil in a large pot and cook the onion and carrots until '
        'soft.',
        minutes: 8,
      ),
      _S('Add the garlic, cumin and paprika and stir for 1 minute.'),
      _S(
        'Add the lentils, tomatoes and broth. Bring to a boil, then simmer '
        'until the lentils fall apart.',
        minutes: 25,
      ),
      _S(
        'Blend part of the soup for a creamier texture, if you like. Stir in '
        'the lemon juice and season with salt.',
      ),
    ],
  ),
  SampleRecipe(
    title: 'Chili con carne',
    description: 'A big pot of chili for the week. Better the next day.',
    cuisine: ['Tex-Mex'],
    meal: ['Dinner'],
    course: ['Main'],
    diet: ['Gluten-free', 'High-protein', 'Meal prep'],
    servings: 6,
    prep: 15,
    cook: 60,
    effort: Effort.medium,
    costCents: 230,
    fridgeDays: 4,
    freezerDays: 90,
    freezeHow: 'Cool, then freeze flat in bags.',
    reheatHow: 'Thaw overnight, then simmer until hot.',
    variants: [
      SampleVariant('Stovetop', cook: 60),
      SampleVariant('Slow cooker', cook: 360),
    ],
    ingredients: '''
1 tbsp vegetable oil
1 lb ground beef
1 onion, chopped
1 red bell pepper, chopped
3 cloves garlic, minced
2 tbsp chili powder
2 tsp ground cumin
1 tsp dried oregano
1 can crushed tomatoes
2 cans kidney beans, drained
1 cup beef broth
1 tsp salt''',
    steps: [
      _S(
        'Heat the oil in a large pot over medium-high heat. Brown the beef '
        'with the onion and pepper.',
        minutes: 8,
      ),
      _S('Add the garlic and spices and stir for 1 minute.'),
      _S(
        'Add the tomatoes, beans, broth and salt. Bring to a boil, then '
        'cover and simmer on low, stirring now and then.',
        minutes: 45,
        only: 'Stovetop',
      ),
      _S(
        'Move everything to the slow cooker and add the tomatoes, beans, '
        'broth and salt. Cook on low.',
        minutes: 360,
        only: 'Slow cooker',
      ),
      _S('Taste and adjust the salt. Serve with rice, sour cream or cheese.'),
    ],
  ),
  SampleRecipe(
    title: 'Fluffy pancakes',
    description: 'Weekend pancakes from basic pantry ingredients.',
    cuisine: ['American'],
    method: ['Stovetop'],
    meal: ['Breakfast'],
    diet: ['Vegetarian'],
    servings: 4,
    prep: 5,
    cook: 15,
    effort: Effort.easy,
    costCents: 60,
    freezerDays: 60,
    freezeHow: 'Freeze cooled pancakes with paper between them.',
    reheatHow: 'Toast straight from frozen.',
    ingredients: '''
1.5 cups flour
2 tbsp sugar
2 tsp baking powder
1/2 tsp salt
1.25 cups milk
1 egg
3 tbsp butter, melted
maple syrup, to serve''',
    steps: [
      _S('Whisk the flour, sugar, baking powder and salt in a bowl.'),
      _S(
        'Whisk the milk, egg and melted butter in another bowl. Pour into '
        'the dry ingredients and stir until just combined; a few lumps are '
        'fine.',
      ),
      _S(
        'Heat a lightly buttered pan over medium heat. Pour in 1/4 cup of '
        'batter per pancake.',
      ),
      _S(
        'Cook until bubbles form on top, then flip and cook 1 minute more.',
        minutes: 2,
      ),
      _S('Serve warm with maple syrup.'),
    ],
  ),
  SampleRecipe(
    title: 'Tuna melt',
    description: 'A toasty, cheesy sandwich from a can of tuna.',
    cuisine: ['American'],
    method: ['Stovetop'],
    meal: ['Lunch'],
    course: ['Sandwich'],
    diet: ['High-protein'],
    servings: 2,
    prep: 5,
    cook: 8,
    effort: Effort.easy,
    costCents: 180,
    ingredients: '''
1 can tuna, drained
3 tbsp mayonnaise
1 celery stalk, finely chopped
1 tsp lemon juice
4 slices bread
4 slices cheddar
1 tbsp butter''',
    steps: [
      _S('Mix the tuna, mayonnaise, celery and lemon juice. Add pepper.'),
      _S(
        'Butter one side of each slice of bread. Put two slices butter side '
        'down, add the cheese and tuna, and top with the other two, butter '
        'side up.',
      ),
      _S(
        'Cook in a pan over medium-low heat until golden and the cheese '
        'melts, about 4 minutes per side.',
        minutes: 4,
      ),
    ],
  ),
  SampleRecipe(
    title: 'Easy pad thai',
    description: 'Sweet, sour and salty noodles that beat takeout.',
    cuisine: ['Thai'],
    method: ['Stovetop'],
    meal: ['Dinner'],
    course: ['Main'],
    diet: ['Dairy-free'],
    servings: 2,
    prep: 15,
    cook: 10,
    effort: Effort.medium,
    costCents: 300,
    fridgeDays: 2,
    ingredients: '''
4 oz rice noodles
2 tbsp vegetable oil
8 oz shrimp, peeled
2 cloves garlic, minced
2 eggs
1 cup bean sprouts
3 green onions, cut into lengths
1/4 cup roasted peanuts, chopped
1 lime, cut into wedges

Sauce:
3 tbsp fish sauce
2 tbsp brown sugar
2 tbsp lime juice
1 tbsp soy sauce
1 tsp sriracha, optional''',
    steps: [
      _S(
        'Soak the noodles in hot water until soft but still chewy, then '
        'drain.',
        minutes: 8,
      ),
      _S('Stir the sauce ingredients together until the sugar dissolves.'),
      _S(
        'Heat the oil in a wok over high heat. Cook the shrimp and garlic '
        'until the shrimp turn pink, then push them to one side.',
        minutes: 2,
      ),
      _S('Scramble the eggs in the empty side of the pan.'),
      _S('Add the noodles and sauce and toss until the noodles soak it up.'),
      _S(
        'Toss in the bean sprouts and green onions. Serve topped with '
        'peanuts and lime wedges.',
      ),
    ],
  ),
  SampleRecipe(
    title: 'Teriyaki chicken rice bowls',
    description: 'Sticky homemade teriyaki over rice. Great for meal prep.',
    cuisine: ['Japanese'],
    method: ['Stovetop'],
    meal: ['Lunch', 'Dinner'],
    course: ['Main'],
    diet: ['Dairy-free', 'High-protein', 'Meal prep'],
    servings: 4,
    prep: 10,
    cook: 20,
    effort: Effort.easy,
    costCents: 260,
    fridgeDays: 4,
    freezerDays: 60,
    ingredients: '''
1.5 lb boneless chicken thighs, cut into pieces
1 tbsp vegetable oil
2 cups uncooked rice
2 cups broccoli florets
1 tsp sesame seeds
2 green onions, sliced

Teriyaki sauce:
1/2 cup soy sauce
3 tbsp honey
2 tbsp rice vinegar
2 cloves garlic, minced
1 tsp grated ginger
1 tbsp cornstarch''',
    steps: [
      _S('Cook the rice.', minutes: 18),
      _S('Whisk the sauce ingredients with 1/4 cup water.'),
      _S(
        'Heat the oil in a large pan over medium-high heat and cook the '
        'chicken until golden and cooked through.',
        minutes: 8,
      ),
      _S(
        'Add the broccoli and a splash of water, cover, and steam.',
        minutes: 3,
      ),
      _S('Pour in the sauce and stir until thick and glossy, about 2 minutes.'),
      _S('Serve over the rice with sesame seeds and green onions.'),
    ],
  ),
  SampleRecipe(
    title: 'Beef bulgogi',
    description: 'Thin-sliced beef in a sweet soy marinade, cooked in minutes.',
    cuisine: ['Korean'],
    method: ['Stovetop'],
    meal: ['Dinner'],
    course: ['Main'],
    diet: ['Dairy-free', 'High-protein'],
    servings: 4,
    prep: 15,
    cook: 10,
    effort: Effort.medium,
    costCents: 400,
    leadTimeMinutes: 120,
    advancePrep:
        'Marinate the beef in the fridge for at least 2 hours (overnight is '
        'fine).',
    fridgeDays: 3,
    freezerDays: 90,
    freezeHow: 'Freeze raw in the marinade; thaw overnight in the fridge.',
    notes: 'Freeze the steak for 20 minutes first: it slices thin much easier.',
    ingredients: '''
1.5 lb flank steak, very thinly sliced
1/2 cup soy sauce
3 tbsp brown sugar
1 tbsp sesame oil
4 cloves garlic, minced
1 tbsp grated ginger
1/2 pear, grated
3 green onions, sliced
1 tbsp vegetable oil
1 tsp sesame seeds''',
    steps: [
      _S(
        'Mix the soy sauce, sugar, sesame oil, garlic, ginger and pear. Add '
        'the beef, toss, and refrigerate for at least 2 hours.',
      ),
      _S(
        'Heat the oil in a large pan over high heat. Cook the beef in '
        'batches, without crowding, until caramelized.',
        minutes: 3,
      ),
      _S(
        'Top with green onions and sesame seeds. Serve with rice and '
        'kimchi.',
      ),
    ],
  ),
  SampleRecipe(
    title: 'Black bean quesadillas',
    description: 'Crispy, cheesy and ready in 15 minutes.',
    cuisine: ['Mexican'],
    method: ['Stovetop'],
    meal: ['Lunch', 'Dinner'],
    course: ['Main'],
    diet: ['Vegetarian'],
    servings: 2,
    prep: 5,
    cook: 10,
    effort: Effort.easy,
    costCents: 150,
    ingredients: '''
1 can black beans, drained and rinsed
1 cup shredded Monterey Jack
1/2 cup corn kernels
1/2 tsp ground cumin
4 large tortillas
1/2 cup salsa
1 tbsp vegetable oil''',
    steps: [
      _S('Mash the beans lightly with the cumin.'),
      _S(
        'Spread the beans over half of each tortilla, top with corn and '
        'cheese, and fold.',
      ),
      _S(
        'Cook in a lightly oiled pan over medium heat until golden and the '
        'cheese melts, about 3 minutes per side.',
        minutes: 3,
      ),
      _S('Cut into wedges and serve with salsa.'),
    ],
  ),
  SampleRecipe(
    title: 'Hummus with veggie sticks',
    description: 'Smooth hummus in 10 minutes. Keeps for days.',
    cuisine: ['Middle Eastern'],
    method: ['No-cook'],
    meal: ['Snack'],
    course: ['Appetizer'],
    diet: ['Vegan', 'Gluten-free'],
    servings: 6,
    prep: 10,
    effort: Effort.easy,
    costCents: 70,
    fridgeDays: 5,
    tools: ['Food processor'],
    ingredients: '''
1 can chickpeas, drained
1/4 cup tahini
1 lemon, juiced
1 clove garlic
2 tbsp olive oil
1/2 tsp salt
3 tbsp ice water
2 carrots, cut into sticks
1 cucumber, cut into sticks''',
    steps: [
      _S(
        'Blend the tahini and lemon juice in a food processor for 1 minute, '
        'until creamy.',
      ),
      _S(
        'Add the chickpeas, garlic, oil and salt and blend, adding the ice '
        'water a spoonful at a time, until very smooth.',
        minutes: 3,
      ),
      _S('Serve with the carrot and cucumber sticks.'),
    ],
  ),
  SampleRecipe(
    title: 'Banana bread',
    description: 'Turns brown bananas into a loaf that freezes well.',
    cuisine: ['American'],
    method: ['Oven'],
    meal: ['Breakfast', 'Snack'],
    course: ['Dessert'],
    diet: ['Vegetarian'],
    servings: 10,
    prep: 15,
    cook: 60,
    effort: Effort.easy,
    costCents: 40,
    fridgeDays: 7,
    freezerDays: 90,
    freezeHow: 'Wrap slices one by one, so you can take out one at a time.',
    tools: ['Loaf pan'],
    ingredients: '''
3 ripe bananas, mashed
1/3 cup butter, melted
3/4 cup brown sugar
1 egg
1 tsp vanilla extract
1 tsp baking soda
1/4 tsp salt
1.5 cups flour''',
    steps: [
      _S('Heat the oven to 350°F (175°C) and grease a loaf pan.'),
      _S(
        'Mix the bananas and melted butter, then stir in the sugar, egg and '
        'vanilla.',
      ),
      _S(
        'Sprinkle the baking soda and salt over, then fold in the flour '
        'until just combined.',
      ),
      _S(
        'Pour into the pan and bake until a skewer comes out clean, 55 to 65 '
        'minutes.',
        minutes: 60,
      ),
      _S('Cool in the pan for 10 minutes, then on a rack.', minutes: 10),
    ],
  ),
  SampleRecipe(
    title: 'Mug omelette',
    description: 'A protein-packed breakfast in the microwave, in 3 minutes.',
    cuisine: ['American'],
    method: ['Microwave'],
    meal: ['Breakfast'],
    diet: ['Vegetarian', 'Gluten-free', 'High-protein'],
    servings: 1,
    prep: 2,
    cook: 2,
    effort: Effort.easy,
    costCents: 90,
    ingredients: '''
2 eggs
2 tbsp milk
2 tbsp shredded cheddar
1 handful spinach, chopped
salt and pepper''',
    steps: [
      _S('Grease a large microwave-safe mug.'),
      _S(
        'Beat in the eggs and milk with a fork, then stir in the cheese, '
        'spinach, salt and pepper.',
      ),
      _S(
        'Microwave for 1 minute, stir, then microwave 30 to 60 seconds more '
        'until set.',
        minutes: 2,
      ),
    ],
  ),
  SampleRecipe(
    title: 'Pesto pasta salad',
    description: 'Pasta salad that keeps for lunches all week.',
    cuisine: ['Italian'],
    method: ['Stovetop'],
    meal: ['Lunch'],
    course: ['Salad'],
    diet: ['Vegetarian', 'Meal prep'],
    servings: 4,
    prep: 10,
    cook: 12,
    effort: Effort.easy,
    costCents: 180,
    fridgeDays: 4,
    ingredients: '''
12 oz rotini pasta
1/2 cup basil pesto
1 cup cherry tomatoes, halved
8 oz mozzarella pearls
1/4 cup grated parmesan
2 cups baby spinach
1 tbsp lemon juice''',
    steps: [
      _S('Cook the pasta in salted boiling water until al dente.', minutes: 10),
      _S('Drain and rinse under cold water to cool it down.'),
      _S(
        'Toss with the pesto, lemon juice, tomatoes, mozzarella, spinach and '
        'parmesan. Season to taste.',
      ),
    ],
  ),
  SampleRecipe(
    title: 'Shakshuka',
    description: 'Eggs poached in spiced tomato sauce. Breakfast or dinner.',
    cuisine: ['Middle Eastern'],
    method: ['Stovetop', 'One-pot'],
    meal: ['Breakfast', 'Dinner'],
    course: ['Main'],
    diet: ['Vegetarian', 'Gluten-free'],
    servings: 3,
    prep: 10,
    cook: 25,
    effort: Effort.easy,
    costCents: 150,
    ingredients: '''
2 tbsp olive oil
1 onion, chopped
1 red bell pepper, chopped
3 cloves garlic, minced
1 tsp ground cumin
1 tsp smoked paprika
1/4 tsp chili flakes
1 can crushed tomatoes
6 eggs
1/4 cup crumbled feta
parsley, chopped
crusty bread, to serve''',
    steps: [
      _S(
        'Heat the oil in a large pan and cook the onion and pepper until '
        'soft.',
        minutes: 8,
      ),
      _S('Add the garlic and spices and stir for 1 minute.'),
      _S(
        'Add the tomatoes, season with salt, and simmer until thickened.',
        minutes: 10,
      ),
      _S(
        'Make 6 wells in the sauce and crack an egg into each. Cover and cook '
        'until the whites are set but the yolks are runny.',
        minutes: 6,
      ),
      _S('Top with feta and parsley and serve with bread for dipping.'),
    ],
  ),
  SampleRecipe(
    title: 'Garlic butter shrimp',
    description: 'Juicy shrimp in garlic butter, ready in 15 minutes.',
    cuisine: ['American'],
    method: ['Stovetop'],
    meal: ['Dinner'],
    course: ['Main'],
    diet: ['Gluten-free', 'Low-carb', 'High-protein'],
    servings: 2,
    prep: 5,
    cook: 8,
    effort: Effort.easy,
    costCents: 450,
    fridgeDays: 2,
    ingredients: '''
1 lb large shrimp, peeled and deveined
3 tbsp butter
5 cloves garlic, minced
1/4 tsp red pepper flakes
1/2 lemon, juiced
2 tbsp chopped parsley
salt and pepper''',
    steps: [
      _S('Pat the shrimp dry and season with salt and pepper.'),
      _S(
        'Melt 1 tbsp of the butter in a large pan over medium-high heat. '
        'Cook the shrimp in one layer until pink on both sides, then move '
        'them to a plate.',
        minutes: 3,
      ),
      _S(
        'Lower the heat, add the rest of the butter, the garlic and the '
        'pepper flakes, and cook for 1 minute.',
      ),
      _S(
        'Return the shrimp, add the lemon juice and parsley, and toss. Serve '
        'with rice, pasta or bread.',
      ),
    ],
  ),
  SampleRecipe(
    title: 'Pulled pork',
    description: 'Tender, smoky pulled pork for sandwiches all week.',
    cuisine: ['American', 'BBQ', 'Southern'],
    meal: ['Dinner'],
    course: ['Main', 'Sandwich'],
    diet: ['Dairy-free', 'High-protein', 'Meal prep'],
    servings: 8,
    prep: 15,
    cook: 480,
    effort: Effort.medium,
    costCents: 260,
    fridgeDays: 4,
    freezerDays: 90,
    freezeHow: 'Freeze in portions with some of the juices.',
    reheatHow: 'Warm covered in a pan with a splash of broth.',
    variants: [
      SampleVariant('Slow cooker', cook: 480),
      SampleVariant('Instant Pot', cook: 75, total: 105),
    ],
    ingredients: '''
3 lb pork shoulder
2 tbsp brown sugar
1 tbsp smoked paprika
1 tsp garlic powder
1 tsp onion powder
2 tsp salt
1 tsp black pepper
1 onion, sliced
1/2 cup chicken broth
1 cup barbecue sauce
8 burger buns''',
    steps: [
      _S('Mix the sugar and spices and rub them all over the pork.'),
      _S(
        'Put the onion and broth in the slow cooker and the pork on top. '
        'Cook on low until it falls apart.',
        minutes: 480,
        only: 'Slow cooker',
      ),
      _S(
        'Cut the pork into 4 pieces. Put the onion and broth in the pot and '
        'the pork on top. Pressure cook on high for 75 minutes, then let the '
        'pressure release naturally for 15 minutes.',
        minutes: 75,
        only: 'Instant Pot',
      ),
      _S(
        'Shred the pork with two forks, removing any fat. Stir in the '
        'barbecue sauce and some of the cooking juices.',
      ),
      _S('Serve on the buns, with coleslaw if you like.'),
    ],
  ),
];
