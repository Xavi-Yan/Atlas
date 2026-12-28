"""Builds Atlas's offline country guide (Resources/SampleData/country_guide.json).

Every fact names the official page it was checked against. To add a country, read its sources, add
an entry here and update CHECKED. A country without checked facts stays out of the file.

Usage (from the repository root):  python3 -I Tools/build_country_guide.py Atlas/Resources/SampleData/country_guide.json [wikivoyage-dir]
With a folder of Wikivoyage phrasebook pages (ph_Japanese.txt, ...), every phrase is checked against them.
"""
import json, re, sys

CHECKED = '2026-12-27'
def src(title, url): return {'title': title, 'url': url}
def fact(short, text, *sources): return {'short': short, 'text': text, 'sources': list(sources)}
def num(service, number): return {'service': service, 'number': number}
def fcdo(country, slug): return src(f'UK Foreign Office: {country}', f'https://www.gov.uk/foreign-travel-advice/{slug}/getting-help')

IEC = src('IEC World Plugs', 'https://www.iec.ch/world-plugs')
JNTO = src('Japan National Tourism Organization', 'https://www.japan.travel/en/faq/')
BRITAIN = src('VisitBritain', 'https://www.visitbritain.com/en/plan-your-trip/useful-information')
GREECE = src('Visit Greece', 'https://www.visitgreece.gr/en/did-you-know')
EU112 = src('European Commission: 112', 'https://digital-strategy.ec.europa.eu/en/policies/112')

COUNTRIES = [
    {'code': 'JP', 'name': 'Japan', 'language': 'ja',
     'emergency': [num('Police', '110'), num('Fire and ambulance', '119')],
     'emergencySources': [fcdo('Japan', 'japan'), src('Fire and Disaster Management Agency', 'https://www.fdma.go.jp/publication/portal/items/portal001_pamphiet_english.pdf')],
     'plugs': ['A', 'B'], 'voltage': 100, 'plugSources': [IEC, JNTO],
     'tipping': fact('No tipping', 'Japan has no tipping culture. Pay the amount on the bill.', JNTO),
     'tapWater': fact('Safe to drink', 'Tap water is safe to drink, and restaurants often serve water for free.', JNTO)},
    {'code': 'US', 'name': 'United States', 'language': None,
     'emergency': [num('Police, fire, ambulance', '911')], 'emergencySources': [fcdo('United States', 'usa')],
     'plugs': ['A', 'B'], 'voltage': 120, 'plugSources': [IEC],
     'tipping': fact('Expected', "Tipping is customary and expected. New York's tourism office gives 20% of the pre-tax bill as the standard for table service. Check the bill first: a tip may already be included, especially for larger groups.",
                     src('New York City Tourism', 'https://www.nyctourism.com/tipping-sales-tax/')),
     'tapWater': fact('Safe from public supplies', "The environment agency calls the country's drinking water supply one of the safest in the world. Private wells aren't covered by the same rules.",
                      src('US Environmental Protection Agency', 'https://www.epa.gov/ground-water-and-drinking-water/basic-information-about-your-drinking-water'))},
    {'code': 'GB', 'name': 'United Kingdom', 'language': None,
     'emergency': [num('Police, fire, ambulance', '999'), num('Also works', '112')],
     'emergencySources': [src('GOV.UK: 999 and 112', 'https://www.gov.uk/guidance/999-and-112-the-uks-national-emergency-numbers'), BRITAIN],
     'plugs': ['G'], 'voltage': 230, 'plugSources': [IEC, BRITAIN],
     'tipping': fact('Optional', "Tipping isn't expected, but it's polite after good service. Some restaurants add an optional service charge, and you can choose whether to pay it.", BRITAIN),
     'tapWater': fact('Safe to drink', "Tap water is clean and safe to drink. In a public toilet, drink it only if a sign says it's drinking water.", BRITAIN)},
    {'code': 'FR', 'name': 'France', 'language': 'fr',
     'emergency': [num('Any emergency', '112'), num('Ambulance', '15'), num('Police', '17'), num('Fire', '18')],
     'emergencySources': [fcdo('France', 'france'), EU112],
     'plugs': ['C', 'E'], 'voltage': 230, 'plugSources': [IEC],
     'tipping': fact('Optional', 'Service is already included in the bill. For especially good service, you may leave 5–10%.',
                     src('Paris tourist office', 'https://parisjetaime.com/eng/article/prices-spending-tipping-a524')),
     'tapWater': fact('Safe to drink', 'Tap water can be drunk safely unless the local authorities say otherwise. Restaurants with table service must offer it for free.',
                      src('French Ministry of Health', 'https://sante.gouv.fr/eau-du-robinet'),
                      src('French consumer agency', 'https://www.economie.gouv.fr/dgccrf/les-fiches-pratiques/restaurants-droits-et-obligations-des-professionnels'))},
    {'code': 'GR', 'name': 'Greece', 'language': 'el',
     'emergency': [num('Any emergency', '112'), num('Ambulance', '166')],
     'emergencySources': [src('UK Foreign Office: health in Greece', 'https://www.gov.uk/foreign-travel-advice/greece/health'), EU112],
     'plugs': ['C', 'F'], 'voltage': 230, 'plugSources': [IEC],
     'tipping': fact('Optional', 'A tip is not required, but 5–10% is appreciated in restaurants for good service.', GREECE),
     'tapWater': fact('Meets EU standards', "Tap water meets EU standards, says the tourism office. If you're unsure, ask where you're staying.", GREECE)},
]

def book(name, voice, page, phrases):
    return {'name': name, 'voice': voice, 'checkedBy': '',
            'sources': [src(f'Wikivoyage {name} phrasebook, CC BY-SA', f'https://en.wikivoyage.org/wiki/{page}_phrasebook')],
            'phrases': [{'english': e, 'local': l, 'say': s} for e, l, s in phrases]}

PHRASEBOOKS = {
    'ja': book('Japanese', 'ja-JP', 'Japanese', [
        ('Hello', 'こんにちは。', 'konnichiwa'), ('Thank you', 'ありがとう。', 'arigatō'), ('Please', 'お願いします。', 'onegai shimasu'),
        ('Excuse me', 'すみません。', 'sumimasen'), ('Yes', 'はい。', 'hai'), ('Do you speak English?', '英語が話せますか？', 'eigo ga hanasemasu ka'),
        ("I don't understand", '分かりません。', 'wakarimasen'), ('How much?', 'いくら？', 'ikura'),
        ('Where is the toilet?', 'トイレはどこですか？', 'toire wa doko desu ka'), ('Please help!', '助けて！', 'tasukete')]),
    'fr': book('French', 'fr-FR', 'French', [
        ('Hello', 'Bonjour.', 'bawn-ZHOOR'), ('Thank you', 'Merci.', 'merr-SEE'), ('Please', "S'il vous plaît.", 'seel voo PLEH'),
        ('Excuse me', 'Excusez-moi.', 'ehk-SKEW-zay MWAH'), ('Yes', 'Oui.', 'WEE'), ('Do you speak English?', 'Parlez-vous anglais ?', 'par-lay VOO ahng-LEH'),
        ("I don't understand", 'Je ne comprends pas.', 'zhuh nuh KOHM-prahn pah'), ('How much is this?', 'Combien ça coûte ?', 'COMM-bee-yan SAH coot'),
        ('Where is the toilet?', 'Où sont les toilettes ?', 'OOH sohn leh twah-LET'), ('Help!', 'Au secours !', 'oh suh-KOOR')]),
    'el': book('Greek', 'el-GR', 'Greek', [
        ('Hello', 'Γεια σας.', 'YAH sahss'), ('Thank you', 'Ευχαριστώ.', 'ef-hah-rees-TOH'), ('Please', 'Παρακαλώ.', 'pah-rah-kah-LOH'),
        ('Excuse me', 'Συγγνώμη.', 'see-GHNO-mee'), ('Yes', 'Ναι.', 'neh'), ('Do you speak English?', 'Μιλάτε αγγλικά;', 'mee-LAH-teh ang-glee-KAH'),
        ("I don't understand", 'Δεν καταλαβαίνω.', 'dhen kah-tah-lah-VEH-no'), ('How much does it cost?', 'Πόσο κοστίζει;', 'POH-soh kohs-TEE-zee'),
        ('Where is the toilet?', 'Πού είναι η τουαλέτα;', 'poo EE-neh ee too-ah-LEH-tah'), ('Help!', 'Βοήθεια!', 'voh-EE-thee-yah')]),
}
PHRASEBOOKS['el']['sources'].append(GREECE)  # "How much does it cost?" comes from Visit Greece.

def main(out, pages=None):
    if pages:
        def bare(t): return re.sub(r'[\W_]+', '', t.lower().replace('ύ', 'υ').replace('ώ', 'ω'))
        for key, b in PHRASEBOOKS.items():
            text = bare(re.sub(r'[()]', '', open(f"{pages}/ph_{b['name']}.txt", encoding='utf-8').read()))
            for p in b['phrases']:
                print('ok ' if bare(p['local']) in text else 'NOT FOUND', b['name'], p['english'], p['local'])
    for c in COUNTRIES:
        assert c['language'] is None or c['language'] in PHRASEBOOKS
    json.dump({'checkedOn': CHECKED, 'countries': COUNTRIES, 'phrasebooks': PHRASEBOOKS}, open(out, 'w', encoding='utf-8'), ensure_ascii=False, indent=1)
    print(len(COUNTRIES), 'countries')

if __name__ == '__main__':
    main(*sys.argv[1:])
