//
//  MusicCatalog.swift
//  MyApp
//
//  Artists Chef picks songs from, per genre, each tagged calm or lively.
//  A draft: edit freely. Names must match how the artist is written in Apple's store,
//  because Chef only keeps songs whose artist name matches exactly.
//

import Foundation

enum Mood: String, Codable, CaseIterable {
    case calm, lively
}

struct CatalogArtist: Hashable {
    let name: String
    let mood: Mood
}

enum MusicCatalog {
    private static func c(_ name: String) -> CatalogArtist { CatalogArtist(name: name, mood: .calm) }
    private static func l(_ name: String) -> CatalogArtist { CatalogArtist(name: name, mood: .lively) }

    /// The artists for one genre, or none for a genre Chef doesn't know.
    static func artists(for genre: String) -> [CatalogArtist] { byGenre[genre] ?? [] }

    static let byGenre: [String: [CatalogArtist]] = [
        // Pop & indie
        "Pop": [l("Dua Lipa"), l("Harry Styles"), l("Taylor Swift"), c("Ed Sheeran"), c("Adele"), c("Billie Eilish"),
                l("Bruno Mars"), c("Coldplay")],
        "Indie": [l("Arctic Monkeys"), l("The Strokes"), l("Vampire Weekend"), l("Phoenix"), c("Bon Iver"),
                  c("Fleet Foxes"), c("Big Thief"), l("Alvvays")],
        "Indie pop": [l("MGMT"), l("Foster the People"), c("Lorde"), c("Clairo"), l("Two Door Cinema Club"),
                      l("Passion Pit"), l("The 1975"), c("Phoebe Bridgers")],
        "Alternative": [c("Radiohead"), l("R.E.M."), l("The Cure"), l("Pixies"), c("Portishead"),
                        l("Florence + The Machine"), l("Arcade Fire"), c("The National")],
        "Singer-songwriter": [c("Joni Mitchell"), c("Norah Jones"), c("Jack Johnson"), c("Ben Howard"),
                              c("James Taylor"), c("Damien Rice"), l("Carole King"), l("Paul Simon")],
        "Dream pop": [c("Beach House"), c("Cocteau Twins"), c("Mazzy Star"), c("Slowdive"),
                      c("Cigarettes After Sex"), c("Men I Trust"), l("Wild Nothing"), l("DIIV")],
        // Rock
        "Rock": [l("Foo Fighters"), l("The Black Keys"), l("Red Hot Chili Peppers"), l("Kings of Leon"),
                 l("Queens of the Stone Age"), l("The White Stripes"), c("Pearl Jam"), c("Fleetwood Mac")],
        "Classic rock": [l("The Rolling Stones"), l("Queen"), l("Led Zeppelin"), l("The Beatles"),
                         l("Creedence Clearwater Revival"), c("Eagles"), c("Pink Floyd"), c("Dire Straits")],
        "Punk": [l("Ramones"), l("The Clash"), l("Green Day"), l("Buzzcocks"), l("Blink-182"), l("Bad Religion"),
                 l("The Offspring"), l("Social Distortion")],
        "Metal": [l("Metallica"), l("Iron Maiden"), l("Black Sabbath"), l("Judas Priest"), c("Opeth"), l("Ghost"),
                  l("Mastodon"), l("Gojira")],
        // Soul & funk
        "Soul": [l("Aretha Franklin"), c("Otis Redding"), c("Al Green"), c("Marvin Gaye"), c("Sam Cooke"),
                 l("Stevie Wonder"), c("Bill Withers"), l("Curtis Mayfield")],
        "Neo-soul": [c("Erykah Badu"), c("D'Angelo"), c("Jill Scott"), c("Lauryn Hill"), c("Maxwell"),
                     c("Leon Bridges"), c("Michael Kiwanuka"), l("Alicia Keys")],
        "R&B": [c("Frank Ocean"), c("SZA"), c("H.E.R."), c("Daniel Caesar"), l("The Weeknd"), l("Usher"),
                l("Beyoncé"), l("Brandy")],
        "Funk": [l("James Brown"), l("Parliament"), l("Earth, Wind & Fire"), l("Kool & The Gang"), l("Vulfpeck"),
                 l("Sly & The Family Stone"), l("The Meters"), c("Khruangbin")],
        "Disco": [l("Donna Summer"), l("Bee Gees"), l("CHIC"), l("Gloria Gaynor"), l("Sister Sledge"), l("ABBA"),
                  l("KC and the Sunshine Band"), l("Village People")],
        "Gospel": [c("Mahalia Jackson"), l("Kirk Franklin"), l("The Staple Singers"), l("Sister Rosetta Tharpe"),
                   c("CeCe Winans"), l("Andraé Crouch")],
        // Hip-hop
        "Hip-hop": [l("Kendrick Lamar"), l("A Tribe Called Quest"), l("De La Soul"), c("Common"),
                    l("Anderson .Paak"), c("Mos Def"), c("J. Cole"), l("Outkast")],
        "Old-school hip-hop": [l("Run-DMC"), l("Grandmaster Flash & The Furious Five"), l("Eric B. & Rakim"),
                               l("LL Cool J"), l("Beastie Boys"), l("Salt-N-Pepa"), l("Public Enemy"),
                               c("Gang Starr")],
        "German rap": [l("Die Fantastischen Vier"), l("Fettes Brot"), l("Casper"), l("Marteria"), c("Cro"),
                       c("Max Herre"), l("Samy Deluxe"), l("Peter Fox")],
        "Lo-fi beats": [c("Nujabes"), c("J Dilla"), c("Tomppabeats"), c("Jinsang"), c("Idealism"), c("Kupla"),
                        c("Philanthrope")],
        // Jazz & blues
        "Jazz": [c("Miles Davis"), c("John Coltrane"), c("Ella Fitzgerald"), c("Chet Baker"),
                 l("The Dave Brubeck Quartet"), l("Herbie Hancock"), l("Art Blakey & The Jazz Messengers"),
                 l("Louis Armstrong")],
        "Swing": [l("Benny Goodman"), l("Count Basie"), l("Duke Ellington"), l("Glenn Miller"), l("Artie Shaw"),
                  l("Louis Prima"), c("Django Reinhardt"), c("Ella Fitzgerald")],
        "Jazz piano": [c("Bill Evans"), l("Oscar Peterson"), c("Thelonious Monk"), c("Keith Jarrett"),
                       c("Brad Mehldau"), c("Ahmad Jamal"), l("Erroll Garner"), l("Herbie Hancock")],
        // Jazz from East and Southeast Asia, for Thai, Vietnamese and Japanese dishes.
        "Asian jazz": [c("Nguyên Lê"), c("Sadao Watanabe"), l("Hiromi"), c("Toshiko Akiyoshi"), c("Ryo Fukui"),
                       c("Ryuichi Sakamoto"), l("Casiopea"), l("Khruangbin")],
        "Bossa nova": [c("João Gilberto"), c("Antônio Carlos Jobim"), c("Astrud Gilberto"), c("Stan Getz"),
                       l("Sérgio Mendes"), c("Elis Regina"), l("Jorge Ben Jor"), c("Bebel Gilberto")],
        "Blues": [l("B.B. King"), l("Muddy Waters"), l("John Lee Hooker"), c("Etta James"), l("Howlin' Wolf"),
                  l("Stevie Ray Vaughan"), l("Albert King"), c("Big Mama Thornton")],
        // Latin
        "Latin": [l("Juanes"), l("Shakira"), l("Gloria Estefan"), c("Natalia Lafourcade"), c("Jorge Drexler"),
                  l("Carlos Vives"), c("Julieta Venegas"), l("Café Tacvba")],
        "Salsa": [l("Celia Cruz"), l("Héctor Lavoe"), l("Willie Colón"), l("Rubén Blades"), l("Marc Anthony"),
                  l("Grupo Niche"), l("Oscar D'León"), l("Fania All Stars")],
        "Cuban son": [c("Buena Vista Social Club"), c("Compay Segundo"), c("Ibrahim Ferrer"), c("Omara Portuondo"),
                      l("Los Van Van"), l("Septeto Nacional Ignacio Piñeiro"), l("Orquesta Aragón"),
                      c("Eliades Ochoa")],
        "Cumbia": [l("Los Ángeles Azules"), l("Celso Piña"), l("Bomba Estéreo"), l("La Sonora Dinamita"),
                   l("Totó la Momposina"), c("Chancha Vía Circuito"), l("Systema Solar"),
                   l("Los Wemblers de Iquitos")],
        "Bachata": [l("Romeo Santos"), l("Aventura"), c("Juan Luis Guerra"), c("Prince Royce"), c("Frank Reyes"),
                    l("Anthony Santos")],
        "Reggaeton": [l("Bad Bunny"), l("Daddy Yankee"), l("J Balvin"), l("KAROL G"), l("Ozuna"),
                      l("Rauw Alejandro")],
        "Tango": [c("Carlos Gardel"), c("Astor Piazzolla"), l("Gotan Project"), l("Bajofondo"), c("Aníbal Troilo"),
                  l("Juan D'Arienzo")],
        "Andean folk": [l("Los Kjarkas"), c("Inti-Illimani"), c("Illapu"), c("Savia Andina"), l("Los Jaivas"),
                        c("Chaskinakuy")],
        // Electronic
        "Electronic": [l("Daft Punk"), c("Moby"), l("The Chemical Brothers"), l("Caribou"), c("Four Tet"),
                       c("Röyksopp"), l("Justice"), c("Bonobo")],
        "House": [l("Frankie Knuckles"), l("Disclosure"), l("Kerri Chandler"), l("Masters At Work"),
                  l("Fred again.."), l("Purple Disco Machine"), l("Honey Dijon")],
        "Deep house": [c("Larry Heard"), c("Moodymann"), c("Lane 8"), c("Ben Böhmer"), c("Nils Hoffmann"),
                       c("Yotto"), l("Kerri Chandler")],
        "Techno": [l("Jeff Mills"), l("Richie Hawtin"), l("Carl Cox"), l("Charlotte de Witte"), l("Amelie Lens"),
                   l("Paul Kalkbrenner"), l("Stephan Bodzin"), c("Kraftwerk")],
        "Synthwave": [l("The Midnight"), l("FM-84"), c("Timecop1983"), l("Kavinsky"), l("GUNSHIP"),
                      l("Perturbator"), c("Com Truise")],
        "Ambient": [c("Brian Eno"), c("Aphex Twin"), c("Harold Budd"), c("Stars of the Lid"),
                    c("Hiroshi Yoshimura"), c("Tycho"), c("Jon Hopkins")],
        "Chillout": [c("Zero 7"), c("Air"), c("Thievery Corporation"), c("Morcheeba"), c("Nightmares On Wax"),
                     c("Kruder & Dorfmeister"), l("St Germain"), c("Bonobo")],
        // Africa & Caribbean
        "Afrobeats": [l("Burna Boy"), l("Wizkid"), l("Davido"), c("Tems"), l("Rema"), l("Ayra Starr"),
                      l("Fela Kuti"), l("Tiwa Savage")],
        "Amapiano": [l("Kabza De Small"), l("DJ Maphorisa"), l("Uncle Waffles"), l("Tyler ICU"), l("Focalistic"),
                     l("Major League DJz")],
        "Highlife": [l("E.T. Mensah"), l("Ebo Taylor"), l("Osibisa"), l("Pat Thomas"), l("Victor Uwaifo"),
                     l("Oliver De Coque")],
        "Reggae": [c("Bob Marley & The Wailers"), l("Peter Tosh"), l("Toots & The Maytals"), l("Jimmy Cliff"),
                   c("Burning Spear"), c("Dennis Brown"), c("Gregory Isaacs"), l("Steel Pulse")],
        "Dancehall": [l("Sean Paul"), l("Shaggy"), l("Beenie Man"), l("Shenseea"), l("Popcaan"), l("Koffee"),
                      l("Super Cat")],
        // Europe
        "Italian classics": [c("Lucio Dalla"), l("Domenico Modugno"), c("Mina"), l("Adriano Celentano"),
                             c("Lucio Battisti"), c("Paolo Conte"), l("Fred Buscaglione"), c("Ornella Vanoni")],
        "French chanson": [c("Édith Piaf"), c("Charles Aznavour"), c("Serge Gainsbourg"), c("Jacques Brel"),
                           c("Françoise Hardy"), c("Georges Brassens"), c("Yves Montand"), l("Joe Dassin")],
        "German pop": [l("Herbert Grönemeyer"), l("Nena"), c("AnnenMayKantereit"), c("Clueso"), l("Mark Forster"),
                       c("Tim Bendzko"), l("Wir sind Helden"), l("Silbermond")],
        "Schlager": [l("Helene Fischer"), l("Roland Kaiser"), l("Udo Jürgens"), l("Andrea Berg"),
                     l("Wolfgang Petry"), c("Vicky Leandros"), c("Howard Carpendale"), l("Matthias Reim")],
        "Flamenco": [c("Paco de Lucía"), c("Camarón de la Isla"), c("Vicente Amigo"), c("Tomatito"), l("ROSALÍA"),
                     c("Estrella Morente"), l("Gipsy Kings"), c("Diego El Cigala")],
        // Asia
        "City pop": [l("Tatsuro Yamashita"), l("Mariya Takeuchi"), l("Anri"), c("Taeko Ohnuki"),
                     l("Miki Matsubara"), c("Tomoko Aran"), l("Junko Ohashi"), c("Hiroshi Sato")],
        "K-pop": [l("BTS"), l("BLACKPINK"), l("TWICE"), l("NewJeans"), c("IU"), l("SEVENTEEN"), l("Red Velvet"),
                  l("BIGBANG")],
        "J-pop": [c("Hikaru Utada"), l("YOASOBI"), l("Kenshi Yonezu"), l("Perfume"), l("Official HIGE DANdism"),
                  c("Aimyon"), c("Fujii Kaze"), l("Mrs. GREEN APPLE")],
        "Bollywood": [l("A.R. Rahman"), c("Arijit Singh"), c("Shreya Ghoshal"), c("Lata Mangeshkar"),
                      l("Kishore Kumar"), l("Asha Bhosle"), l("Vishal-Shekhar"), l("Shankar-Ehsaan-Loy")],
        // Classical & calm (performers, because the store lists them as the artist)
        "Classical": [c("Lang Lang"), c("Yo-Yo Ma"), c("Hilary Hahn"), l("Academy of St Martin in the Fields"),
                      l("Berliner Philharmoniker"), l("Martha Argerich"), c("Daniel Barenboim"),
                      l("Anne-Sophie Mutter")],
        "Baroque": [l("The English Concert"), l("Il Giardino Armonico"), l("Academy of Ancient Music"),
                    c("Jordi Savall"), c("Glenn Gould"), l("Cecilia Bartoli"), l("Europa Galante"),
                    c("Andreas Scholl")],
        "Solo piano": [c("Ludovico Einaudi"), c("Yiruma"), c("Ólafur Arnalds"), c("Nils Frahm"), c("Max Richter"),
                       c("Joep Beving"), c("Chilly Gonzales"), c("Hania Rani")],
        "Film scores": [l("Hans Zimmer"), l("John Williams"), c("Ennio Morricone"), c("Howard Shore"),
                        c("Joe Hisaishi"), c("Alexandre Desplat"), l("Ramin Djawadi"), c("Thomas Newman")],
        // Country & folk
        "Folk": [c("Simon & Garfunkel"), c("Bob Dylan"), c("Nick Drake"), c("Joan Baez"), l("Mumford & Sons"),
                 l("The Lumineers"), c("José González"), c("Fleet Foxes")],
        "Country": [l("Johnny Cash"), l("Dolly Parton"), c("Willie Nelson"), c("Kacey Musgraves"),
                    c("Chris Stapleton"), l("Shania Twain"), c("Patsy Cline"), l("Luke Combs")],
        "Americana": [c("Jason Isbell"), c("Emmylou Harris"), l("The Avett Brothers"), c("Brandi Carlile"),
                      c("Gillian Welch"), l("Tyler Childers"), l("Old Crow Medicine Show"), l("Sturgill Simpson")],
    ]
}
