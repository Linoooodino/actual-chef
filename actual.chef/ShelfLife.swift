//
//  ShelfLife.swift
//  How long 750 common foods usually keep, in days from the day you bring them home.
//
//  Based on the USDA FoodKeeper data. Gaps are filled with cautious estimates
//  (best-by-dates.csv says which). A reminder, never a safety promise: the date on the pack comes first.
//

import Foundation

/// How long one food keeps, unopened and stored well.
struct ShelfLife: Equatable {
    /// `.days(7)`, or `.years` for food that doesn't really go off, like salt.
    enum Time: Equatable {
        case days(Int)
        case years
    }

    let name: String
    let fridge: Time?
    let freezer: Time?
    let shelf: Time?
    /// Once it's open: in the fridge, or in the cupboard for dry food.
    let opened: Time?

    /// Days for one of the app's places ("Fridge", "Shelf", "Freezer").
    /// nil when it keeps for years, or when freezing it isn't recommended.
    func days(in place: String) -> Int? {
        switch place {
        case "Freezer": Self.number(freezer)
        // Cupboard food keeps at least as long in the fridge.
        case "Fridge": Self.number(fridge ?? shelf ?? .days(1))
        // Fridge or freezer food left in the cupboard: use it right away.
        default: Self.number(shelf ?? .days(1))
        }
    }

    /// Days left after opening it, or nil if we don't know or it keeps for years.
    var daysAfterOpening: Int? { Self.number(opened) }

    private static func number(_ time: Time?) -> Int? {
        if case .days(let days)? = time { return days }
        return nil
    }
}

extension ShelfLife {
    /// The food with this name. Only whole names count, so "Grandma's jam" finds nothing:
    /// homemade food keeps differently from a sealed jar. Plurals, accents and words like "organic" don't matter.
    static func find(_ name: String) -> ShelfLife? {
        let parts = words(name)
        guard !parts.isEmpty else { return nil }
        if let exact = byName[parts.joined(separator: " ")] { return exact }
        if let same = byStem[key(parts)] { return same }
        let plain = parts.filter { !ignored.contains($0) }
        return plain.isEmpty || plain.count == parts.count ? nil : byStem[key(plain)]
    }

    /// Words that don't change how long food keeps.
    private static let ignored: Set<String> = ["organic", "bio", "fresh", "ripe", "large", "small", "medium", "big",
                                               "free", "range", "local", "regional", "raw"]

    /// Other spellings of single words.
    private static let sameWord: [String: String] = [
        "canned": "tinned", "tin": "tinned", "yoghurt": "yogurt", "chilli": "chilly", "chili": "chilly",
        "zucchini": "courgette", "eggplant": "aubergine", "arugula": "rocket", "cilantro": "coriander",
        "beet": "beetroot", "filet": "fillet", "wholewheat": "wholemeal", "lasagna": "lasagne",
    ]

    private static func words(_ text: String) -> [String] {
        text.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "en"))
            .lowercased()
            .split { !$0.isLetter }
            .map(String.init)
    }

    /// "cherry tomatoes" and "cherry tomato" get the same key.
    private static func key(_ words: [String]) -> String {
        words.map { word in
            let single = stem(word)
            return sameWord[single] ?? single
        }
        .joined(separator: " ")
    }

    private static func stem(_ word: String) -> String {
        if word.hasSuffix("ies") { return String(word.dropLast(3)) + "y" }
        if word.hasSuffix("ie") { return String(word.dropLast(2)) + "y" }
        for ending in ["oes", "ches", "shes"] where word.hasSuffix(ending) { return String(word.dropLast(2)) }
        if word.hasSuffix("s") && !word.hasSuffix("ss") { return String(word.dropLast()) }
        return word
    }

    /// Every food, in aisle order.
    static let all: [ShelfLife] = rows.map(\.food)

    private static let byName: [String: ShelfLife] = lookup { words($0).joined(separator: " ") }
    private static let byStem: [String: ShelfLife] = lookup { key(words($0)) }

    private static func lookup(_ makeKey: (String) -> String) -> [String: ShelfLife] {
        var result: [String: ShelfLife] = [:]
        // Main names first, so they win over the "also used for" names.
        for row in rows where result[makeKey(row.food.name)] == nil { result[makeKey(row.food.name)] = row.food }
        for row in rows {
            for other in row.otherNames where result[makeKey(other)] == nil { result[makeKey(other)] = row.food }
        }
        return result
    }

    private struct Row {
        let food: ShelfLife
        let otherNames: [String]
    }

    private static let rows: [Row] = table.split(separator: "\n").compactMap { line in
        let parts = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
        guard parts.count >= 5 else { return nil }          // the aisle headings
        let food = ShelfLife(name: parts[0], fridge: time(parts[1]), freezer: time(parts[2]),
                             shelf: time(parts[3]), opened: time(parts[4]))
        let others = parts.count > 5 ? parts[5].split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) } : []
        return Row(food: food, otherNames: others)
    }

    /// "7" is 7 days, "x" keeps for years, "-" means not there.
    private static func time(_ text: String) -> Time? {
        text == "x" ? .years : Int(text).map { .days($0) }
    }

    /// Name | fridge | freezer | shelf | after opening | also used for
    private static let table = """
    // Fruit & Veg
    Apples|35|240|21|-
    Pears|4|60|3|-|Nectarines, Mirabelles, Greengages, Damsons, Flat peaches
    Peaches|4|60|3|-
    Plums|4|60|3|-
    Apricots|4|-|2|-
    Bananas|3|75|4|-
    Avocado|4|-|3|-
    Lemons|16|-|10|-|Tangerines, Satsumas, Pomelo, Bergamots
    Limes|16|-|10|-
    Oranges|16|-|10|-
    Blood oranges|16|-|10|-
    Grapefruit|16|-|10|-
    Mandarins|16|-|10|-
    Clementines|16|-|10|-
    Gooseberries|7|360|1|-
    Lychees|7|360|1|-
    Strawberries|2|300|1|-
    Raspberries|2|300|1|-
    Cherries|2|300|1|-
    Sour cherries|2|300|1|-
    Blueberries|10|300|1|-
    Berries|4|360|1|-|Redcurrants, Blackcurrants, Elderberries, Mixed berries
    Blackberries|4|360|1|-
    Cranberries|60|360|2|-
    Grapes|7|30|1|-|Green grapes
    Red grapes|7|30|1|-
    Kiwis|4|-|5|-
    Melon|14|30|3|3
    Galia melon|14|30|3|3
    Watermelon|4|360|2|-
    Cantaloupe melon|10|360|3|-
    Honeydew melon|4|360|4|-
    Mango|7|210|4|-|Passion fruit
    Papaya|7|210|4|-
    Pineapple|6|330|2|-
    Plantains|4|330|5|-
    Pomegranate|60|330|4|-
    Guava|3|-|3|-
    Dragon fruit|18|330|4|-
    Coconut|18|-|7|-
    Rhubarb|5|300|1|-
    Figs|4|180|1|-
    Quinces|21|180|5|-
    Persimmons|5|180|3|-
    Fruit salad|3|-|-|3|Cut pineapple
    Cut melon|3|-|-|3
    Cherry tomatoes|5|-|10|-|Vine tomatoes
    Plum tomatoes|5|-|10|-
    Tomatoes|7|60|5|-
    Beef tomatoes|7|60|5|-
    Cucumber|5|-|2|-
    Mini cucumbers|5|-|2|-
    Peppers|9|210|3|-|Green peppers, Bell peppers, Paprika peppers
    Red peppers|9|210|3|-
    Yellow peppers|9|210|3|-
    Pointed peppers|9|210|3|-
    Chillies|7|270|3|-|Red chillies, Green chillies
    Jalapenos|7|270|3|-
    Courgettes|4|330|3|-
    Aubergines|6|210|1|-
    Butternut squash|60|330|28|-|Acorn squash
    Hokkaido squash|60|330|28|-
    Pumpkin|120|300|75|-
    Potatoes|-|-|45|-|Waxy potatoes, Floury potatoes
    New potatoes|-|-|45|-
    Sweet potatoes|-|-|18|-
    Onions|60|330|30|-|White onions
    Red onions|60|330|30|-
    Shallots|60|330|30|-
    Spring onions|7|330|2|-|Scallions
    Garlic|-|30|30|-
    Wild garlic|7|-|2|-
    Ginger|18|180|4|-|Fresh turmeric
    Galangal|18|180|4|-
    Carrots|18|330|4|-|Parsley root, Rainbow carrots
    Parsnips|18|330|4|-
    Baby carrots|28|90|4|-
    Beetroot|10|210|1|-
    Cooked beetroot|14|-|-|-
    Radishes|12|-|1|-|Black radish
    Daikon radish|12|-|1|-
    Turnips|14|270|3|-
    Swede|18|270|7|-
    Celeriac|7|240|-|-
    Kohlrabi|7|300|2|-
    Salsify|14|240|3|-|Horseradish root
    Jerusalem artichokes|14|240|3|-
    Broccoli|4|330|1|-|Broccolini
    Tenderstem broccoli|4|330|1|-
    Cauliflower|4|330|1|-
    Romanesco|4|330|1|-
    Brussels sprouts|4|330|1|-
    White cabbage|10|330|2|-|Savoy cabbage
    Red cabbage|10|330|2|-
    Pointed cabbage|10|330|2|-
    Chinese cabbage|10|330|2|-
    Kale|4|300|1|-
    Cavolo nero|4|300|1|-
    Swiss chard|10|300|1|-
    Pak choi|2|330|1|-
    Spring greens|2|330|1|-|Beet greens
    Mustard greens|2|330|1|-
    Salad|5|-|1|-|Lamb's lettuce, Oak leaf lettuce, Butterhead lettuce, Green salad
    Lettuce|5|-|1|-
    Spinach|5|-|1|-
    Endive|5|-|1|-
    Iceberg lettuce|10|-|1|-|Little gem lettuce
    Romaine lettuce|10|-|1|-
    Rocket|5|-|1|-
    Radicchio|18|-|2|-
    Chicory|18|-|2|-
    Baby spinach|4|-|-|1|Bagged salad
    Salad mix|4|-|-|1
    Watercress|4|-|-|1
    Cress|4|-|-|1
    Celery|10|330|1|-
    Fennel|7|-|1|-
    Asparagus|4|150|1|-|Green asparagus
    White asparagus|4|150|1|-
    Artichokes|10|-|2|-
    Leeks|10|330|2|-
    Corn|2|240|1|-|Sweetcorn, Corn on the cob
    Green beans|4|240|1|-|Broad beans, Wax beans
    Runner beans|4|240|1|-
    Peas|4|240|1|-
    Sugar snap peas|4|240|1|-
    Mangetout|4|240|1|-
    Edamame|4|300|-|-
    Okra|2|330|1|-
    Bean sprouts|3|-|-|-|Radish sprouts
    Alfalfa sprouts|3|-|-|-
    Mushrooms|5|330|1|-|Portobello mushrooms, King oyster mushrooms, Enoki mushrooms
    Chestnut mushrooms|5|330|1|-
    Oyster mushrooms|5|330|1|-
    Shiitake mushrooms|5|330|1|-
    Chanterelles|5|330|1|-
    Porcini mushrooms|5|330|1|-
    Fresh basil|10|45|5|-
    Thai basil|7|45|5|-
    Parsley|2|105|1|-
    Flat-leaf parsley|2|105|1|-
    Coriander|8|45|3|-|Dill, Chervil, Lemon balm, Marjoram, Oregano plant, Sorrel
    Mint|8|45|3|-
    Chives|8|45|3|-
    Tarragon|8|45|3|-
    Sage|8|45|3|-
    Rosemary sprigs|14|45|7|-|Bay sprigs
    Thyme sprigs|14|45|7|-
    Lemongrass|8|180|-|-
    Curry leaves|14|180|3|-
    Lime leaves|14|180|3|-
    Cut vegetables|3|-|-|2|Stir-fry vegetables, Vegetable sticks
    Soup vegetables|3|-|-|2
    Fresh chestnuts|30|-|14|-
    Bamboo shoots|14|-|-|5
    // Bread & Bakery
    Bread|-|90|4|-|White bread, Farmhouse bread, Walnut bread, Potato bread, Loaf
    Sourdough bread|-|90|4|-
    Rye bread|-|90|6|-|Spelt bread, Seeded bread
    Mixed rye bread|-|90|6|-
    Wholemeal bread|-|90|4|-
    Toast|-|90|7|-|Sandwich bread, Milk rolls, Crumpets
    Wholemeal toast|-|90|7|-
    Brioche|-|90|7|-
    Burger buns|-|90|7|-
    Hot dog buns|-|90|7|-
    English muffins|-|90|7|-
    Pumpernickel|-|90|21|7
    Ciabatta|-|90|2|-|Olive bread, Turkish flatbread
    Focaccia|-|90|2|-
    Flatbread|-|90|2|-
    Baguette|-|90|1|-|Wholemeal rolls, Chocolate croissants
    Rolls|-|90|1|-
    Pretzel rolls|-|90|1|-
    Pretzels|-|90|1|-
    Croissants|-|90|1|-
    Bagels|-|90|2|-
    Pita bread|-|90|4|2|Chapatis
    Naan|-|90|4|2
    Wraps|-|180|30|7|Wholemeal wraps
    Flour tortillas|-|180|30|7
    Corn tortillas|75|-|30|-
    Part-baked rolls|-|90|60|3
    Part-baked baguette|-|90|60|3
    Taco shells|-|-|180|14
    Doughnuts|-|60|2|-|Donuts
    Muffins|-|75|5|-|Chocolate muffins
    Blueberry muffins|-|75|5|-
    Danish pastries|4|90|2|-|Strudel
    Apple turnovers|4|90|2|-
    Cinnamon rolls|-|90|2|-
    Cake|5|90|3|-|Chocolate cake, Lemon cake, Marble cake, Sponge cake
    Carrot cake|5|90|3|-
    Cupcakes|5|90|3|-
    Brownies|5|90|3|-
    Banana bread|5|90|3|-
    Apple pie|3|90|2|-|Plum cake
    Cherry pie|3|90|2|-
    Cheesecake|5|135|-|5
    Cream cake|3|-|-|3
    Eclairs|3|-|-|3
    Tiramisu|1|60|-|-
    Fruit cake|360|360|180|-
    Stollen|-|90|30|-|Panettone
    Gingerbread|-|90|30|-
    Pancakes|3|60|2|-|Crêpes
    Waffles|3|60|2|-
    Scones|3|60|2|-
    Macarons|4|90|2|-
    Meringues|-|-|14|-
    Breadcrumbs|-|-|180|-
    Croutons|165|345|165|-
    Puff pastry|14|60|-|3|Filo pastry, Croissant dough
    Shortcrust pastry|14|60|-|3
    Pizza dough|14|60|-|3
    Cookie dough|14|60|-|3
    // Dairy & Eggs
    Milk|7|90|-|3|Semi-skimmed milk
    Whole milk|7|90|-|3
    Skimmed milk|7|90|-|3
    Goat's milk|7|90|-|3
    Chocolate milk|7|90|-|3
    Long-life milk|90|90|270|6
    Lactose-free milk|10|-|-|5
    Almond milk|30|-|90|6|Soy milk, Rice milk, Coconut drink, Cashew milk, Hazelnut milk, Pea milk
    Oat milk|30|-|90|6
    Buttermilk|10|90|-|4
    Kefir|14|-|-|3|Drinking yogurt, Whey drink
    Ayran|14|-|-|3
    Yogurt|10|45|-|4|Natural yogurt, Vanilla yogurt
    Greek yogurt|10|45|-|4
    Fruit yogurt|10|45|-|4
    Skyr|10|45|-|4
    Soy yogurt|14|-|-|4|Oat yogurt
    Coconut yogurt|14|-|-|4
    Quark|8|-|-|3|Fruit quark
    Herb quark|8|-|-|3
    Cream|10|105|-|4|Whipping cream, Heavy cream
    Double cream|10|105|-|4
    Single cream|7|105|-|4
    Oat cream|30|-|90|4|Cooking cream
    Soy cream|30|-|90|4
    Sour cream|21|-|-|5|Schmand, Clotted cream
    Crème fraîche|21|-|-|5
    Mascarpone|21|-|-|5
    Spray cream|24|-|-|21
    Butter|45|225|2|21|Unsalted butter
    Salted butter|45|225|2|21
    Herb butter|45|225|2|21
    Margarine|180|360|2|60
    Vegan butter|180|360|2|60
    Ghee|548|-|210|90
    Clarified butter|548|-|210|90
    Eggs|21|-|14|-|Duck eggs
    Quail eggs|21|-|14|-
    Boiled eggs|7|-|1|-
    Egg whites|2|360|-|-
    Egg yolks|2|360|-|-
    Liquid egg|7|-|-|3
    Eggnog|4|-|-|2
    Cottage cheese|14|-|-|7
    Cream cheese|14|-|-|7|Vegan cream cheese
    Herb cream cheese|14|-|-|7
    Ricotta|14|-|-|7
    Mozzarella|14|60|-|2|Mozzarella balls, Buffalo mozzarella
    Burrata|14|60|-|2
    Grated cheese|30|105|-|7
    Grated mozzarella|30|105|-|7
    Grated parmesan|30|90|-|14
    Cheese|24|180|-|24|Gouda, Comte, Tilsit cheese, Butter cheese, Leerdammer, Appenzeller, Raclette cheese, Provolone, Smoked cheese
    Cheddar|24|180|-|24
    Emmental|24|180|-|24
    Gruyere|24|180|-|24
    Edam|24|180|-|24
    Mountain cheese|24|180|-|24
    Manchego|24|180|-|24
    Parmesan|28|180|-|24|Pecorino
    Grana padano|28|180|-|24
    Processed cheese slices|24|-|-|7|Cheese spread triangles
    Cheese slices|24|-|-|7
    Brie|10|180|-|5|Soft cheese, Limburger, Munster cheese, Taleggio
    Camembert|10|180|-|5
    Goat's cheese|10|180|-|5
    Blue cheese|21|90|-|10|Stilton
    Gorgonzola|21|90|-|10
    Roquefort|21|90|-|10
    Feta|30|-|-|5|Vegan feta
    Shepherd's cheese|30|-|-|5
    Halloumi|45|90|-|3|Paneer
    Grilling cheese|45|90|-|3
    Cheese sticks|60|-|-|5
    Vegan cheese|60|-|-|5
    Rice pudding|21|-|-|3|Vanilla pudding, Panna cotta, Crème caramel
    Chocolate pudding|21|-|-|3
    Custard|21|-|-|3
    Long-life cream|180|-|180|4
    Evaporated cream|180|-|180|4
    // Meat & Fish
    Minced meat|1|90|-|-|Minced veal, Steak tartare, Mince
    Minced beef|1|90|-|-|Ground beef
    Minced pork|1|90|-|-|Ground pork
    Mixed mince|1|90|-|-
    Minced lamb|1|90|-|-
    Minced turkey|1|90|-|-
    Minced chicken|1|90|-|-
    Burger patties|1|90|-|-
    Meatballs|1|90|-|-
    Whole chicken|1|360|-|-
    Whole turkey|1|360|-|-
    Chicken|1|270|-|-|Diced chicken, Chicken strips, Turkey escalopes, Turkey legs, Diced turkey, Chicken fillet
    Chicken breast|1|270|-|-
    Chicken thighs|1|270|-|-
    Chicken wings|1|270|-|-
    Chicken drumsticks|1|270|-|-
    Chicken legs|1|270|-|-
    Turkey breast|1|270|-|-
    Duck|1|180|-|-|Duck legs, Guinea fowl, Quail, Pheasant
    Duck breast|1|180|-|-
    Goose|1|180|-|-
    Chicken livers|1|90|-|-
    Chicken hearts|1|90|-|-
    Liver|1|90|-|-|Tongue, Tripe
    Kidneys|1|90|-|-
    Steak|3|120|-|-|Flank steak, T-bone steak
    Rump steak|3|120|-|-
    Sirloin steak|3|120|-|-
    Ribeye steak|3|120|-|-
    Fillet steak|3|120|-|-
    Beef|3|120|-|-|Beef short ribs, Beef roulades, Beef shin, Oxtail, Beef cheeks
    Roast beef joint|3|120|-|-
    Beef brisket|3|120|-|-
    Diced beef|3|120|-|-
    Goulash meat|3|120|-|-
    Pork|3|120|-|-|Pork schnitzel, Diced pork, Pork knuckle
    Pork chops|3|120|-|-
    Pork loin|3|120|-|-
    Pork fillet|3|120|-|-
    Pork belly|3|120|-|-
    Pork shoulder|3|120|-|-
    Pork neck|3|120|-|-
    Spare ribs|3|120|-|-
    Veal|3|120|-|-|Veal escalopes, Veal shank
    Lamb|3|120|-|-|Lamb chops, Lamb shoulder, Lamb fillet, Diced lamb, Rack of lamb
    Leg of lamb|3|120|-|-
    Venison|3|120|-|-|Wild boar
    Marinated chicken|1|90|-|-|Raw kebab skewers
    Marinated steak|2|90|-|-|Marinated pork
    Raw sausages|1|30|-|-|Raw bratwurst, Fresh chorizo, Merguez
    Bratwurst|5|60|-|3|Cooked sausages
    Sausages|5|60|-|3
    Frankfurters|14|30|-|3|Wieners, Hot dog sausages, Cocktail sausages
    White sausage|14|30|-|3
    Vegan sausages|21|60|-|3|Vegetarian sausages
    Bacon|7|30|-|5|Smoked bacon, Streaky bacon, Diced bacon
    Pancetta|7|30|-|5
    Lardons|7|30|-|5
    Prosciutto|75|30|-|5|Parma ham, Black forest ham, Bresaola
    Serrano ham|75|30|-|5
    Ham|14|30|-|3|Cooked ham, Smoked ham, Lyoner sausage, Meat loaf slices, Pastrami, Roast beef slices
    Turkey slices|14|30|-|3
    Chicken slices|14|30|-|3
    Mortadella|14|30|-|3
    Cold cuts|3|30|-|-|Sliced meat from the counter
    Salami|18|45|-|7|Pepperoni slices, Sliced salami, Cabanossi
    Chorizo|18|45|-|7
    Whole salami|60|60|30|21|Air-dried sausage
    Liver sausage|14|60|-|4|Tea sausage, Mettwurst
    Black pudding|14|60|-|4
    Pâté|1|30|-|-|Liver pâté
    Beef jerky|-|-|360|75
    Meat loaf|3|60|-|2|Leberkase
    Pulled pork|3|60|-|2
    Salmon|1|60|-|-|Salmon fillet, Swordfish, Catfish, Carp, Char
    Tuna steak|1|60|-|-
    Mackerel|1|60|-|-
    Trout|1|60|-|-
    Herring|1|60|-|-
    Sardines|1|60|-|-
    Cod|1|180|-|-|Haddock, Hake, Redfish, Tilapia, Pangasius, Zander, Monkfish
    Halibut|1|180|-|-
    Sole|1|180|-|-
    Plaice|1|180|-|-
    Sea bass|1|180|-|-
    Sea bream|1|180|-|-
    Pollock|1|180|-|-
    Smoked salmon|14|60|-|2|Gravlax, Smoked mackerel, Smoked eel
    Smoked trout|14|60|-|2
    Pickled herring|21|-|-|3|Rollmops, Bismarck herring
    Shrimp|1|180|-|-|King prawns, Raw prawns, Crayfish, Prawns
    Cooked prawns|2|60|-|1|North Sea shrimp
    Scallops|1|180|-|-
    Squid|1|180|-|-|Octopus, Cuttlefish, Calamari
    Mussels|1|60|-|-|Clams, Cockles
    Oysters|1|60|-|-
    Crab|1|60|-|-|Crab meat
    Crab sticks|14|180|-|2|Seafood mix
    Caviar|7|-|-|2|Salmon roe
    Tofu|14|150|-|4|Smoked tofu, Silken tofu, Marinated tofu
    Tempeh|10|180|-|4
    Seitan|21|180|-|4|Vegan mince, Vegan burger patties, Vegan nuggets
    Falafel|21|180|-|4
    // Pantry & Spices
    Pasta|-|-|730|365|Farfalle, Linguine, Rigatoni, Cannelloni, Orzo, Vermicelli, Lentil pasta, Gluten-free pasta
    Spaghetti|-|-|730|365
    Penne|-|-|730|365
    Fusilli|-|-|730|365
    Macaroni|-|-|730|365
    Tagliatelle|-|-|730|365
    Lasagne sheets|-|-|730|365
    Wholemeal pasta|-|-|730|365
    Egg noodles|-|-|365|45|Spaetzle noodles
    Noodles|-|-|540|180|Rice noodles, Udon noodles, Soba noodles
    Glass noodles|-|-|540|180
    Ramen noodles|-|-|540|180
    Instant noodles|-|-|540|180
    Rice paper|-|-|540|180
    Fresh pasta|7|60|-|2|Ravioli, Fresh spaetzle, Maultaschen
    Tortellini|7|60|-|2
    Gnocchi|7|60|-|2
    Rice|-|-|730|365|Basmati rice, Wild rice, Parboiled rice, Pudding rice
    Jasmine rice|-|-|730|365
    Risotto rice|-|-|730|365
    Sushi rice|-|-|730|365
    Brown rice|-|-|365|180
    Couscous|-|-|365|180|Giant couscous, Freekeh, Durum wheat
    Semolina|-|-|365|180
    Bulgur|-|-|270|180
    Quinoa|-|-|912|365
    Ready-made polenta|-|-|365|5
    Polenta|-|-|270|180|Cornmeal
    Millet|-|120|60|60
    Buckwheat|-|120|60|60
    Pearl barley|-|360|180|120|Barley
    Spelt grains|-|360|180|120|Farro
    Oats|-|-|360|270|Rolled oats, Porridge oats, Instant oats, Oatmeal
    Oat bran|-|-|120|60|Wheat bran, Wheat germ
    Cereal|-|-|270|75|Cornflakes, Chocolate cereal
    Muesli|-|-|270|75|Crunchy muesli
    Granola|-|-|225|60
    Flour|-|-|270|210|White flour, Pasta flour, Self-raising flour, All-purpose flour, Wheat flour
    Bread flour|-|-|270|210
    Spelt flour|-|-|270|210
    Wholemeal flour|-|-|135|90|Rye flour
    Buckwheat flour|-|60|90|30
    Almond flour|-|270|180|90|Coconut flour, Chickpea flour, Rice flour, Oat flour
    Cornflour|-|-|630|540|Potato starch, Tapioca starch, Cornstarch, Starch
    Baking powder|-|-|360|135
    Bicarbonate of soda|-|-|912|180|Baking soda
    Yeast|-|180|730|120|Dry yeast
    Fresh yeast|14|60|-|5
    Sugar|-|-|x|x|Caster sugar, Cane sugar, Sugar cubes
    Brown sugar|-|-|x|-
    Icing sugar|-|-|x|-|Powdered sugar
    Vanilla sugar|-|-|730|-
    Stevia|-|-|730|x|Sweetener, Erythritol, Xylitol
    Honey|-|-|730|x
    Maple syrup|-|-|730|180
    Agave syrup|-|-|730|180|Date syrup, Golden syrup, Sugar beet syrup, Rice syrup
    Molasses|-|-|548|180
    Gelatine|-|-|1095|-|Agar agar
    Custard powder|-|-|365|105|Pudding powder
    Cocoa powder|-|-|730|365|Drinking chocolate
    Chocolate chips|-|-|548|180|Baking chocolate, Couverture
    Sprinkles|-|-|540|365|Food colouring
    Marzipan|-|-|180|30
    Vanilla extract|-|-|730|-
    Vanilla|-|-|730|180|Vanilla pods, Almond extract
    Desiccated coconut|240|365|365|180
    Olive oil|-|-|270|120|Extra virgin olive oil
    Vegetable oil|-|-|270|120
    Rapeseed oil|-|-|365|120
    Sunflower oil|-|-|365|120
    Linseed oil|-|-|270|60|Walnut oil, Pumpkin seed oil, Hazelnut oil
    Sesame oil|-|-|730|180|Peanut oil
    Coconut oil|-|-|1095|365
    Avocado oil|-|-|730|180
    Lard|365|-|548|270|Vegetable shortening
    Vinegar|-|-|x|x|White wine vinegar
    Red wine vinegar|-|-|x|x
    Rice vinegar|-|-|x|x
    Cider vinegar|-|-|x|x
    Balsamic|-|-|1460|540|Balsamic cream
    Salt|-|-|x|x|Sea salt, Herb salt, Pickling salt
    Pepper|-|-|730|365|White pepper, Mixed pepper
    Peppercorns|-|-|1278|1278|Juniper berries, Cumin seeds, Coriander seeds, Fennel seeds, Caraway seeds, Allspice
    Cinnamon|-|-|1278|1278
    Cinnamon sticks|-|-|1278|1278
    Cloves|-|-|1278|1278
    Nutmeg|-|-|1278|1278
    Star anise|-|-|1278|1278
    Cardamom pods|-|-|1278|1278
    Mustard seeds|-|-|1278|1278
    Saffron|-|-|1278|1278
    Spices|-|-|730|730|Ground cinnamon, Spice mix
    Paprika|-|-|730|730
    Smoked paprika|-|-|730|730
    Turmeric|-|-|730|730
    Cumin|-|-|730|730
    Ground ginger|-|-|730|730
    Ground coriander|-|-|730|730
    Garlic powder|-|-|730|730
    Onion powder|-|-|730|730
    Cayenne pepper|-|-|730|730
    Chilli flakes|-|-|730|730|Chilli powder
    Curry powder|-|-|548|548|Garam masala, Herbes de Provence, Five-spice, Ras el hanout, Za'atar, Gyros seasoning, Barbecue rub, Taco seasoning
    Italian herbs|-|-|548|548
    Bay leaves|-|-|548|548|Dried dill, Dried mint, Dried marjoram, Dried sage
    Oregano|-|-|548|548
    Dried basil|-|-|548|548
    Dried thyme|-|-|548|548
    Dried rosemary|-|-|548|548
    Dried parsley|-|-|548|548
    Dried beans|-|-|548|365|Dried chickpeas, Dried black beans, Dried kidney beans, Dried white beans
    Lentils|-|-|365|365|Red lentils, Brown lentils, Beluga lentils
    Green lentils|-|-|365|365
    Split peas|-|-|365|365
    Chickpeas|-|-|730|3|Tinned lentils, Tinned carrots, Tinned green beans, Tinned mushrooms, Tinned jackfruit
    Kidney beans|-|-|730|3
    White beans|-|-|730|3
    Black beans|-|-|730|3
    Baked beans|-|-|730|3
    Tinned sweetcorn|-|-|730|3
    Tinned peas|-|-|730|3
    Refried beans|-|-|1095|2
    Chopped tomatoes|-|-|450|5|Peeled tomatoes, Tinned pears, Tinned cherries, Fruit cocktail, Tinned mandarins, Tinned tomatoes
    Tinned peaches|-|-|450|5
    Tinned pineapple|-|-|450|5
    Passata|-|-|540|5
    Tomato sauce|-|-|540|4|Pasta sauce, Arrabbiata sauce, Bolognese sauce
    Tomato paste|-|75|810|5|Tomato puree
    Coconut milk|-|90|1278|4
    Coconut cream|-|90|1278|4
    Tuna|-|-|1095|3|Tinned sardines, Tinned mackerel, Tinned salmon, Tinned herring, Tinned tuna
    Anchovies|-|60|1825|4
    Tinned chicken|-|-|1825|3
    Corned beef|-|-|1825|3|Tinned luncheon meat, Tinned sausages
    Apple sauce|-|-|450|8
    Stock cubes|-|-|365|365|Stock powder, Gravy granules
    Packet soup|-|-|365|365
    Stock|-|-|540|3|Vegetable stock, Fish stock
    Chicken stock|-|-|540|3
    Beef stock|-|-|540|3
    Tinned soup|-|-|730|3|Tinned stew, Tinned ravioli
    Soy sauce|-|-|1095|180|Teriyaki sauce, Tamari
    Fish sauce|-|-|730|365
    Oyster sauce|-|-|630|135
    Hoisin sauce|-|-|630|135
    Worcestershire sauce|-|-|365|365
    Ketchup|-|-|365|90|Curry ketchup, Cocktail sauce
    Mustard|-|-|548|180|Dijon mustard, Sweet mustard
    Wholegrain mustard|-|-|548|180
    Mayonnaise|-|-|135|60|Vegan mayonnaise
    Remoulade|-|-|135|60
    Aioli|-|-|180|30|Burger sauce, Garlic sauce, Tartare sauce, Hollandaise sauce
    Barbecue sauce|-|-|365|90
    Chilli sauce|-|-|365|180|Sriracha
    Tabasco|-|-|365|180
    Sambal oelek|-|-|365|180
    Sweet chilli sauce|-|-|540|60|Sweet and sour sauce
    Gochujang|-|-|540|60
    Curry paste|-|-|730|5|Green curry paste, Tom yum paste
    Pesto|-|60|180|3|Red pesto
    Olive tapenade|-|-|270|7|Artichoke paste
    Salsa|-|-|365|10
    Chutney|-|-|365|45|Mango chutney
    Horseradish|360|-|180|105|Wasabi
    Hummus|7|60|-|3|Baba ganoush, Fresh dips
    Tzatziki|7|60|-|3
    Guacamole|7|60|-|3
    Miso|365|-|-|180
    Tahini|-|-|365|60
    Peanut butter|-|-|450|75
    Almond butter|-|-|365|90|Hazelnut butter
    Chocolate spread|-|-|365|90|Biscuit spread, Vegan spread
    Jam|-|-|360|270|Strawberry jam, Cherry jam, Plum jam, Quince jelly
    Raspberry jam|-|-|360|270
    Apricot jam|-|-|360|270
    Orange marmalade|-|-|360|270
    Gherkins|-|-|365|60|Pickled onions, Cornichons, Pickles
    Pickled beetroot|-|-|365|45
    Sauerkraut|-|-|730|14|Red cabbage in a jar, Silverskin onions, Pickled peppers, Mixed pickles
    Artichoke hearts|-|-|730|14
    Roasted peppers|-|-|730|14
    Kimchi|270|-|-|30
    Capers|-|-|730|60
    Olives|-|-|450|14|Black olives, Stuffed olives
    Green olives|-|-|450|14
    Sun-dried tomatoes|-|-|365|135
    Dried mushrooms|-|-|548|90|Dried porcini
    Nori sheets|-|-|540|180|Wakame, Kombu
    Salad dressing|-|-|270|42|Yogurt dressing
    Caesar dressing|-|-|270|42
    Vinaigrette|-|-|270|42
    Cooking cream sauce|-|-|365|3|Curry sauce, White sauce, Cheese sauce
    Raisins|-|-|180|180|Sultanas, Dried mango, Dried apple rings
    Dried apricots|-|-|180|180
    Dried cranberries|-|-|180|180
    Dried figs|-|-|180|180
    Prunes|-|-|180|180
    Banana chips|-|-|180|180
    Dates|360|540|60|60|Medjool dates
    Almonds|240|300|120|-|Flaked almonds
    Ground almonds|240|300|120|-
    Walnuts|315|720|90|-
    Cashews|180|360|90|-
    Pistachios|360|720|90|-
    Pecans|360|720|60|-
    Macadamia nuts|360|720|90|-
    Hazelnuts|270|360|120|-|Ground hazelnuts, Brazil nuts
    Pine nuts|90|270|18|-
    Raw peanuts|360|720|60|-
    Sesame seeds|-|-|730|-
    Sunflower seeds|-|-|360|120
    Pumpkin seeds|180|-|180|90
    Chia seeds|-|-|540|-
    Linseed|-|-|730|-
    Poppy seeds|-|-|365|120|Hemp seeds, Psyllium husks
    Condensed milk|-|-|360|5|Evaporated milk
    Milk powder|-|-|540|90
    Coffee creamer powder|-|-|730|75
    Protein powder|-|-|365|60
    Baking mix|-|-|365|-|Pancake mix, Bread mix, Potato mash powder, Dumpling mix, Couscous salad mix
    // Frozen
    Frozen peas|1|420|-|-|Frozen spinach, Frozen cauliflower, Frozen sweetcorn, Frozen carrots, Frozen stir-fry vegetables, Frozen herbs, Frozen kale
    Frozen broccoli|1|420|-|-
    Frozen green beans|1|420|-|-
    Frozen mixed vegetables|1|420|-|-
    Frozen berries|1|420|-|-|Frozen raspberries, Frozen mango, Frozen cherries, Frozen smoothie mix, Acai puree
    Frozen strawberries|1|420|-|-
    Frozen blueberries|1|420|-|-
    Fries|1|360|-|-|Potato wedges, Potato croquettes, Sweet potato fries, Rosti
    Hash browns|1|360|-|-
    Ice cream|-|180|-|-|Vanilla ice cream, Chocolate ice cream, Vegan ice cream
    Ice lollies|-|270|-|-|Popsicles
    Sorbet|-|270|-|-|Frozen yogurt
    Frozen pizza|1|360|-|-
    Frozen lasagne|1|360|-|-|Frozen ready meal, Frozen spring rolls, Frozen dumplings, Frozen stir-fry
    Fish fingers|1|540|-|-|Breaded fish fillets
    Frozen salmon|1|180|-|-|Frozen cod, Frozen seafood mix
    Frozen prawns|1|180|-|-
    Chicken nuggets|1|60|-|-
    Frozen chicken|1|270|-|-|Frozen turkey
    Frozen minced meat|1|90|-|-|Frozen burger patties, Frozen pretzels, Frozen croissants, Frozen waffles, Frozen cake
    Frozen bread rolls|1|90|-|-
    Frozen edamame|1|730|-|-
    Ice cubes|-|x|-|-
    // Snacks & Sweets
    Dark chocolate|-|-|365|180
    Chocolate|-|-|270|90|Milk chocolate, Nut chocolate, Chocolate eggs, Chocolate-covered nuts
    White chocolate|-|-|270|90
    Chocolate bars|-|-|270|90
    Pralines|-|-|120|30|Truffles, Nougat, Turkish delight, Fudge
    Crisps|-|-|90|10|Vegetable crisps, Corn puffs, Prawn crackers, Potato chips
    Tortilla chips|-|-|90|10
    Salted pretzels|-|-|195|21|Pretzel sticks
    Crackers|-|-|240|105|Grissini, Oatcakes
    Crispbread|-|-|240|105
    Rice crackers|-|-|240|105
    Breadsticks|-|-|240|105
    Rusks|-|-|240|105
    Rice cakes|-|-|240|30|Corn cakes
    Cookies|-|300|150|21|Chocolate chip cookies, Oat biscuits, Sandwich cookies, Wafers, Ladyfingers, Amaretti
    Butter biscuits|-|300|150|21
    Shortbread|-|300|150|21
    Digestive biscuits|-|300|150|21
    Animal biscuits|-|-|225|30
    Cereal bars|-|-|270|-|Protein bars, Nut bars, Date bars
    Gummy bears|-|-|225|30|Wine gums, Fruit gums, Fruit leather
    Liquorice|-|-|225|30
    Sweets|-|-|540|365|Lollipops, Mints, Cough drops
    Chewing gum|-|-|540|365
    Caramels|-|-|540|365
    Marshmallows|-|-|365|30
    Jelly|-|-|300|105
    Ready-made jelly|14|-|-|3|Mousse au chocolat
    Popcorn|-|-|75|10
    Popcorn kernels|-|-|730|365
    Nuts|-|-|180|14|Roasted peanuts, Salted almonds, Roasted cashews, Wasabi peanuts, Roasted chickpeas
    Trail mix|-|-|180|14
    // Drinks
    Water|-|-|x|3|Flavoured water
    Sparkling water|-|-|x|3
    Cola|-|-|270|3|Orangeade, Bitter lemon, Sports drinks, Malt drink, Soda, Coke
    Lemonade|-|-|270|3
    Apple spritzer|-|-|270|3
    Tonic water|-|-|270|3
    Ginger ale|-|-|270|3
    Iced tea|-|-|270|3
    Energy drinks|-|-|270|3
    Orange juice|-|-|180|4|Apple juice, Cherry juice, Grapefruit juice, Cranberry juice, Vegetable juice, Carrot juice, Pear nectar, Mango juice
    Grape juice|-|-|180|4
    Pineapple juice|-|-|180|4
    Multivitamin juice|-|-|180|4
    Tomato juice|-|-|180|4
    Fresh orange juice|2|18|-|-
    Smoothie|7|-|-|2|Chilled juice
    Coconut water|-|-|360|2
    Lime juice|-|-|450|60|Lemon juice
    Coffee|-|-|120|30|Coffee beans, Espresso beans
    Ground coffee|-|-|365|21|Filter coffee
    Instant coffee|-|-|365|75
    Coffee capsules|-|-|365|-|Coffee pods
    Iced coffee|30|-|-|2
    Tea|-|-|810|270|Black tea, Camomile tea, Rooibos tea
    Green tea|-|-|810|270
    Peppermint tea|-|-|810|270
    Fruit tea|-|-|810|270
    Herbal tea|-|-|810|270
    Loose-leaf tea|-|-|730|270|Earl Grey tea
    Matcha|-|-|365|60
    Beer|-|-|180|1|Wheat beer, Radler
    Alcohol-free beer|-|-|180|1
    Cider|-|-|180|1
    Wine|-|-|1460|2|Red wine
    White wine|-|-|548|2|Rose wine
    Sparkling wine|-|-|730|2|Prosecco
    Champagne|-|-|730|2
    Port|-|-|730|30|Sherry, Vermouth
    Vodka|-|-|x|x|Gin, Brandy, Tequila
    Rum|-|-|x|x
    Whisky|-|-|x|x
    Liqueur|-|-|730|180|Aperol, Campari
    Cream liqueur|-|-|210|60
    Cocktail|-|-|365|2|Mulled wine
    Syrup|-|-|365|30|Elderflower cordial, Grenadine
    Kombucha|7|-|-|-
    // Meals
    Leftovers|3|60|-|-|Cooked chicken, Cooked meat, Bolognese, Chilli con carne
    Roast chicken|3|60|-|-
    Cooked fish|3|60|-|-
    Stew|3|60|-|-
    Lasagne|3|60|-|-
    Casserole|3|60|-|-
    Soup|3|60|-|-|Chicken soup, Lentil soup
    Vegetable soup|3|60|-|-
    Cooked pasta|3|30|-|-
    Cooked rice|1|30|-|-|Fried rice
    Sushi|1|30|-|-
    Cooked vegetables|3|30|-|-|Cooked potatoes, Cooked beans, Cooked lentils
    Mashed potatoes|3|30|-|-
    Cooked quinoa|3|180|-|-
    Pizza|3|30|-|-
    Quiche|3|60|-|-
    Potato salad|3|-|-|-
    Pasta salad|3|-|-|-
    Tuna salad|3|-|-|-|Seafood salad
    Egg salad|3|-|-|-|Chicken salad
    Coleslaw|3|-|-|-
    Burger|2|60|-|-|Spring rolls, Doner kebab
    Tacos|2|60|-|-
    Sandwich|2|60|-|-
    Burrito|2|60|-|-
    Ready meal|3|60|-|-|Chilled pizza
    Homemade stock|3|60|-|-
    Baby food jars|-|-|180|2
    Baby formula powder|-|-|365|21
    Baby cereal|-|-|365|28
    Gravy|3|90|-|-|Homemade tomato sauce
    """
}
