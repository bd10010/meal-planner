/// The cost per serving, in cents, that each sample recipe was saved with
/// before schema v5. They were Claude's guesses; from v5 the samples have
/// none, so the estimate shows (D-080). The v5 upgrade clears a sample's
/// cost only while it still equals this, so a cost the owner typed in
/// stays. Frozen: a copy, never read from `sample_recipes.dart`, so later
/// changes to the samples can't change what the upgrade does (D-041).
const oldSampleCostCents = <String, int>{
  'Spaghetti aglio e olio': 120,
  'Chicken fried rice': 220,
  'Overnight oats': 90,
  'Scrambled eggs on toast': 80,
  'Chicken tikka masala': 300,
  'Beef tacos': 250,
  'Sheet pan chicken and vegetables': 280,
  'Honey garlic salmon': 450,
  'Crispy roast potatoes': 60,
  'Greek salad': 230,
  'Red lentil soup': 90,
  'Chili con carne': 230,
  'Fluffy pancakes': 60,
  'Tuna melt': 180,
  'Easy pad thai': 300,
  'Teriyaki chicken rice bowls': 260,
  'Beef bulgogi': 400,
  'Black bean quesadillas': 150,
  'Hummus with veggie sticks': 70,
  'Banana bread': 40,
  'Mug omelette': 90,
  'Pesto pasta salad': 180,
  'Shakshuka': 150,
  'Garlic butter shrimp': 450,
  'Pulled pork': 260,
};
