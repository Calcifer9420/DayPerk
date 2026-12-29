import argparse
import calendar
import csv
import datetime as dt
import hashlib
import io
import json
from pathlib import Path
import urllib.request

YEARS = (2026, 2027)
REVISION = 'dayperk-official-holidays-2026-12-05'
ROOT = Path(__file__).resolve().parents[1]
RESOURCES = ROOT / 'DayPerk/Sources/Resources'


def day(year, month, date):
    return dt.date(year, month, date)


def weekday(year, month, number, index):
    dates = [date for date in calendar.Calendar().itermonthdates(year, month)
             if date.month == month and date.weekday() == number]
    return dates[index - 1] if index > 0 else dates[index]


def easter(year):
    a, b, c = year % 19, year // 100, year % 100
    d, e = b // 4, b % 4
    f = (b + 8) // 25
    g = (b - f + 1) // 3
    h = (19 * a + b - d - g + 15) % 30
    i, k = c // 4, c % 4
    l = (32 + 2 * e + 2 * i - h - k) % 7
    m = (a + 11 * h + 22 * l) // 451
    value = h + l - 7 * m + 114
    return day(year, value // 31, value % 31 + 1)


def shifted(date, count):
    return date + dt.timedelta(days=count)


def monday(date):
    return shifted(date, (7 - date.weekday()) % 7)


def nearest_monday(date):
    return shifted(date, ((-date.weekday() + 3) % 7) - 3)


class AnnualDates:
    def __init__(self, country, year):
        self.country, self.year, self.values = country, year, {}

    def add(self, date, name, counties=None, local=None):
        if date.year != self.year:
            return
        key = (date.isoformat(), name, local or name)
        if key in self.values:
            old = self.values[key]['counties']
            self.values[key]['counties'] = sorted(set(old + counties)) if old is not None and counties is not None else None
            return
        self.values[key] = {'date': date.isoformat(), 'name': name, 'localName': local or name,
                            'countryCode': self.country, 'counties': sorted(counties) if counties is not None else None,
                            'types': ['Public']}

    def observed(self, date, name, counties=None, saturday=True, replace=False):
        observed = monday(date) if date.weekday() == 6 or (saturday and date.weekday() == 5) else date
        if not replace or observed == date:
            self.add(date, name, counties)
        if observed != date:
            self.add(observed, name + ' (observed)', counties)

    def finish(self):
        return sorted(self.values.values(), key=lambda item: (item['date'], item['name']))


def australia(year):
    result = AnnualDates('AU', year)
    regions = ['AU-NSW', 'AU-VIC', 'AU-QLD', 'AU-WA', 'AU-ACT']
    for region in regions:
        counties = [region]
        result.observed(day(year, 1, 1), "New Year's Day", counties)
        result.observed(day(year, 1, 26), 'Australia Day', counties, replace=True)
        result.add(shifted(easter(year), -2), 'Good Friday', counties)
        result.add(shifted(easter(year), 1), 'Easter Monday', counties)
        result.add(easter(year), 'Easter Sunday', counties)
        if region != 'AU-WA':
            result.add(shifted(easter(year), -1), 'Easter Saturday', counties)
        result.add(day(year, 4, 25), 'Anzac Day', counties)
        if region in ['AU-NSW', 'AU-ACT', 'AU-WA'] or (region == 'AU-QLD' and day(year, 4, 25).weekday() == 6):
            observed = monday(day(year, 4, 25))
            if observed != day(year, 4, 25):
                result.add(observed, 'Anzac Day (additional holiday)', counties)
        result.add(day(year, 12, 25), 'Christmas Day', counties)
        result.add(day(year, 12, 26), 'Boxing Day', counties)
        if day(year, 12, 25).weekday() >= 5:
            result.add(day(year, 12, 27), 'Christmas Day (additional holiday)', counties)
        if day(year, 12, 26).weekday() >= 5:
            result.add(day(year, 12, 28), 'Boxing Day (additional holiday)', counties)
        if region == 'AU-WA':
            result.add(weekday(year, 3, 0, 1), 'Labour Day', counties)
            result.add(weekday(year, 6, 0, 1), 'Western Australia Day', counties)
            result.add(weekday(year, 9, 0, -1), "King's Birthday", counties)
        elif region == 'AU-QLD':
            result.add(weekday(year, 5, 0, 1), 'Labour Day', counties)
            result.add(weekday(year, 10, 0, 1), "King's Birthday", counties)
            result.add(weekday(year, 8, 2, 2), 'Royal Queensland Show (Brisbane)', counties)
        else:
            result.add(weekday(year, 6, 0, 2), "King's Birthday", counties)
            if region == 'AU-VIC':
                result.add(weekday(year, 3, 0, 2), 'Labour Day', counties)
                result.add(day(year, 9, 25) if year == 2026 else day(year, 10, 1), 'Friday before the AFL Grand Final', counties)
                result.add(weekday(year, 11, 1, 1), 'Melbourne Cup Day', counties)
            else:
                result.add(weekday(year, 10, 0, 1), 'Labour Day', counties)
                if region == 'AU-ACT':
                    result.add(weekday(year, 3, 0, 2), 'Canberra Day', counties)
                    result.add(monday(day(year, 5, 27)), 'Reconciliation Day', counties)
    return result.finish()


def united_states(year):
    result = AnnualDates('US', year)
    for region in ['US-DC', 'US-CA', 'US-WA', 'US-TX', 'US-FL']:
        counties = [region]
        fixed = [(1, 1, "New Year's Day"), (7, 4, 'Independence Day'),
                 (11, 11, 'Veterans Day'), (12, 25, 'Christmas Day')]
        if region in ['US-DC', 'US-WA', 'US-TX']:
            fixed.append((6, 19, 'Juneteenth'))
        if region == 'US-DC':
            fixed.append((4, 16, 'DC Emancipation Day'))
        for source_year in [year, year + 1]:
            for month, date, name in fixed:
                date = day(source_year, month, date)
                result.add(date, name, counties)
                observed = date
                if region in ['US-DC', 'US-WA', 'US-FL']:
                    observed = shifted(date, -1 if date.weekday() == 5 else 1 if date.weekday() == 6 else 0)
                elif region == 'US-CA':
                    if date.weekday() == 6:
                        observed = shifted(date, 1)
                    elif month == 11 and date.weekday() == 5:
                        observed = shifted(date, -1)
                if observed != date:
                    result.add(observed, name + ' (observed)', counties)
        for month, number, index, name in [(1, 0, 3, 'Martin Luther King Jr. Day'),
                (5, 0, -1, 'Memorial Day'), (9, 0, 1, 'Labor Day'), (11, 3, 4, 'Thanksgiving Day')]:
            result.add(weekday(year, month, number, index), name, counties)
        if region != 'US-FL':
            result.add(weekday(year, 2, 0, 3), "Washington's Birthday", counties)
        if region == 'US-DC':
            result.add(weekday(year, 10, 0, 2), "Indigenous Peoples' Day", counties)
        else:
            name = 'Native American Heritage Day' if region == 'US-WA' else 'Day after Thanksgiving'
            result.add(shifted(weekday(year, 11, 3, 4), 1), name, counties)
        if region == 'US-CA':
            result.add(day(year, 3, 31), 'Farmworkers Day', counties)
        if region == 'US-TX':
            for month, date, name in [(12, 24, 'Christmas Eve'), (12, 26, 'Day after Christmas')]:
                result.add(day(year, month, date), name, counties)
    return result.finish()


def canada(year):
    result = AnnualDates('CA', year)
    for region in ['CA-BC', 'CA-ON', 'CA-QC', 'CA-AB']:
        counties = [region]
        result.observed(day(year, 1, 1), "New Year's Day", counties)
        result.add(shifted(easter(year), -2), 'Good Friday', counties)
        result.add(day(year, 7, 1), 'Canada Day', counties)
        result.add(weekday(year, 9, 0, 1), 'Labour Day', counties)
        result.observed(day(year, 12, 25), 'Christmas Day', counties)
        if region != 'CA-QC':
            result.add(weekday(year, 2, 0, 3), 'Family Day', counties)
            victoria = day(year, 5, 24)
            while victoria.weekday() != 0:
                victoria = shifted(victoria, -1)
            result.add(victoria, 'Victoria Day', counties)
            result.add(weekday(year, 10, 0, 2), 'Thanksgiving Day', counties)
        else:
            result.add(day(year, 6, 24), 'National Holiday of Quebec', counties)
            victoria = day(year, 5, 24)
            while victoria.weekday() != 0:
                victoria = shifted(victoria, -1)
            result.add(victoria, 'National Patriots Day', counties)
        if region in ['CA-BC', 'CA-AB']:
            result.add(day(year, 11, 11), 'Remembrance Day', counties)
        if region == 'CA-BC':
            result.add(weekday(year, 8, 0, 1), 'British Columbia Day', counties)
            result.add(day(year, 9, 30), 'National Day for Truth and Reconciliation', counties)
        if region == 'CA-ON':
            result.add(day(year, 12, 26), 'Boxing Day', counties)
            if day(year, 12, 26).weekday() >= 5:
                result.add(day(year, 12, 28), 'Boxing Day (observed)', counties)
    return result.finish()


def new_zealand(year):
    result = AnnualDates('NZ', year)
    for month, date, name in [(1, 1, "New Year's Day"), (1, 2, "Day after New Year's Day"),
                              (2, 6, 'Waitangi Day'), (4, 25, 'Anzac Day'),
                              (12, 25, 'Christmas Day'), (12, 26, 'Boxing Day')]:
        actual = day(year, month, date)
        result.add(actual, name)
        if actual.weekday() >= 5:
            observed = monday(actual)
            if date == 26 or (month == 1 and date == 2 and day(year, 1, 1).weekday() >= 5):
                occupied = {x['date'] for x in result.values.values()}
                while observed.isoformat() in occupied:
                    observed = shifted(observed, 1)
            result.add(observed, name + ' (observed)')
    result.add(shifted(easter(year), -2), 'Good Friday')
    result.add(shifted(easter(year), 1), 'Easter Monday')
    result.add(weekday(year, 6, 0, 1), "King's Birthday")
    result.add(day(year, 7, 10) if year == 2026 else day(year, 6, 25), 'Matariki')
    result.add(weekday(year, 10, 0, 4), 'Labour Day')
    result.add(nearest_monday(day(year, 1, 29)), 'Auckland Anniversary Day', ['NZ-AUK', 'NZ-WKO'])
    result.add(nearest_monday(day(year, 1, 22)), 'Wellington Anniversary Day', ['NZ-WGN'])
    result.add(weekday(year, 11, 4, 2), 'Canterbury Anniversary Day', ['NZ-CAN'])
    result.add(nearest_monday(day(year, 3, 23)), 'Otago Anniversary Day', ['NZ-OTA'])
    return result.finish()


def germany(year):
    result = AnnualDates('DE', year)
    for month, date, name, local in [(1, 1, "New Year's Day", 'Neujahr'), (5, 1, 'Labour Day', 'Tag der Arbeit'),
            (10, 3, 'German Unity Day', 'Tag der Deutschen Einheit'), (12, 25, 'Christmas Day', 'Erster Weihnachtstag'),
            (12, 26, 'Second Day of Christmas', 'Zweiter Weihnachtstag')]:
        result.add(day(year, month, date), name, local=local)
    for offset, name, local in [(-2, 'Good Friday', 'Karfreitag'), (1, 'Easter Monday', 'Ostermontag'),
            (39, 'Ascension Day', 'Christi Himmelfahrt'), (50, 'Whit Monday', 'Pfingstmontag')]:
        result.add(shifted(easter(year), offset), name, local=local)
    result.add(day(year, 1, 6), 'Epiphany', ['DE-BW', 'DE-BY', 'DE-ST'], 'Heilige Drei Könige')
    result.add(day(year, 3, 8), "International Women's Day", ['DE-BE', 'DE-MV'], 'Internationaler Frauentag')
    result.add(shifted(easter(year), 60), 'Corpus Christi', ['DE-BW', 'DE-BY', 'DE-HE', 'DE-NW', 'DE-RP', 'DE-SL'], 'Fronleichnam')
    result.add(day(year, 8, 15), 'Assumption Day', ['DE-BY', 'DE-SL'], 'Mariä Himmelfahrt')
    result.add(day(year, 10, 31), 'Reformation Day', ['DE-BB', 'DE-HB', 'DE-HH', 'DE-MV', 'DE-NI', 'DE-SH', 'DE-SN', 'DE-ST', 'DE-TH'], 'Reformationstag')
    result.add(day(year, 11, 1), "All Saints' Day", ['DE-BW', 'DE-BY', 'DE-NW', 'DE-RP', 'DE-SL'], 'Allerheiligen')
    date = day(year, 11, 22)
    while date.weekday() != 2:
        date = shifted(date, -1)
    result.add(date, 'Repentance and Prayer Day', ['DE-SN'], 'Buß- und Bettag')
    return result.finish()


def singapore(data, year):
    parsed = json.loads(data)
    rows = parsed['result']['records']
    if parsed.get('success') is not True or parsed['result'].get('total') != len(rows) or not rows:
        raise ValueError('Incomplete Singapore official dataset')
    result = AnnualDates('SG', year)
    for row in rows:
        date = dt.date.fromisoformat(row['date'])
        if date.year != year or not row.get('holiday'):
            raise ValueError('Singapore official dataset year mismatch')
        result.add(date, row['holiday'])
    return result.finish()


def south_korea(year):
    result = AnnualDates('KR', year)
    dates = {
        2026: [(1, 1, "New Year's Day"), (2, 16, 'Seollal Holiday'), (2, 17, 'Seollal'), (2, 18, 'Seollal Holiday'),
               (3, 1, 'Independence Movement Day'), (3, 2, 'Independence Movement Day (observed)'),
               (5, 1, 'Labour Day'), (5, 5, "Children's Day"), (5, 24, "Buddha's Birthday"), (5, 25, "Buddha's Birthday (observed)"),
               (6, 3, 'Local Election Day'), (6, 6, 'Memorial Day'), (7, 17, 'Constitution Day'),
               (8, 15, 'Liberation Day'), (8, 17, 'Liberation Day (observed)'),
               (9, 24, 'Chuseok Holiday'), (9, 25, 'Chuseok'), (9, 26, 'Chuseok Holiday'),
               (10, 3, 'National Foundation Day'), (10, 5, 'National Foundation Day (observed)'), (10, 9, 'Hangul Day'), (12, 25, 'Christmas Day')],
        2027: [(1, 1, "New Year's Day"), (2, 6, 'Seollal Holiday'), (2, 7, 'Seollal'), (2, 8, 'Seollal Holiday'), (2, 9, 'Seollal (observed)'),
               (3, 1, 'Independence Movement Day'), (5, 1, 'Labour Day'), (5, 3, 'Labour Day (observed)'), (5, 5, "Children's Day"),
               (5, 13, "Buddha's Birthday"), (6, 6, 'Memorial Day'), (7, 17, 'Constitution Day'), (7, 19, 'Constitution Day (observed)'),
               (8, 15, 'Liberation Day'), (8, 16, 'Liberation Day (observed)'), (9, 14, 'Chuseok Holiday'), (9, 15, 'Chuseok'), (9, 16, 'Chuseok Holiday'),
               (10, 3, 'National Foundation Day'), (10, 4, 'National Foundation Day (observed)'), (10, 9, 'Hangul Day'), (10, 11, 'Hangul Day (observed)'),
               (12, 25, 'Christmas Day'), (12, 27, 'Christmas Day (observed)')]
    }
    for month, date, name in dates[year]:
        result.add(day(year, month, date), name)
    return result.finish()


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--source-directory', type=Path)
    parser.add_argument('--archive-directory', type=Path)
    args = parser.parse_args()
    captured = []

    def fetch(key, url):
        path = args.source_directory / (key + '.raw') if args.source_directory else None
        data = path.read_bytes() if path is not None and path.exists() else urllib.request.urlopen(
            urllib.request.Request(url, headers={'Accept': 'application/json,text/csv', 'User-Agent': 'DayPerk-Holiday-Source/1.0'}), timeout=20).read(1_000_001)
        if len(data) > 1_000_000:
            raise ValueError('Source exceeds maximum size')
        if args.archive_directory is not None:
            args.archive_directory.mkdir(parents=True, exist_ok=True)
            (args.archive_directory / (key + '.raw')).write_bytes(data)
        captured.append({'id': key, 'url': url, 'sha256': hashlib.sha256(data).hexdigest(), 'bytes': len(data)})
        return data

    govuk = json.loads(fetch('gb', 'https://www.gov.uk/bank-holidays.json'))
    japanese = list(csv.reader(io.StringIO(fetch('jp', 'https://www8.cao.go.jp/chosei/shukujitsu/syukujitsu.csv').decode('cp932'))))
    hongkong = json.loads(fetch('hk', 'https://www.1823.gov.hk/common/ical/en.json').decode('utf-8-sig'))['vcalendar'][0]['vevent']
    snapshots = []
    now = dt.datetime.now(dt.timezone.utc)
    fetched = (now - dt.datetime(2001, 1, 1, tzinfo=dt.timezone.utc)).total_seconds()
    for year in YEARS:
        sg_dataset = {2026: 'd_149b61ad0a22f61c09dc80f2df5bbec8', 2027: 'd_0ba69fc6d56717ff0bf8083c6af3bb84'}[year]
        sg_data = fetch('sg-' + str(year), f'https://data.gov.sg/api/action/datastore_search?resource_id={sg_dataset}&limit=1000')
        tables = {'SG': singapore(sg_data, year), 'AU': australia(year), 'US': united_states(year), 'CA': canada(year),
                  'KR': south_korea(year), 'NZ': new_zealand(year), 'DE': germany(year)}
        uk = AnnualDates('GB', year)
        for division, counties in [('england-and-wales', ['GB-ENG', 'GB-WLS']), ('scotland', ['GB-SCT']), ('northern-ireland', ['GB-NIR'])]:
            for event in govuk[division]['events']:
                if event['date'].startswith(str(year)):
                    uk.add(dt.date.fromisoformat(event['date']), event['title'], counties)
        tables['GB'] = uk.finish()
        jp = AnnualDates('JP', year)
        for row in japanese:
            if row[0].startswith(str(year) + '/'):
                y, m, d = map(int, row[0].split('/'))
                jp.add(day(y, m, d), row[1])
        tables['JP'] = jp.finish()
        hk = AnnualDates('HK', year)
        for event in hongkong:
            date = event['dtstart'][0]
            if date.startswith(str(year)):
                hk.add(day(int(date[:4]), int(date[4:6]), int(date[6:])), event['summary'])
        tables['HK'] = hk.finish()
        fr = AnnualDates('FR', year)
        for zone in ['metropole', 'alsace-moselle']:
            data = json.loads(fetch('fr-' + zone + '-' + str(year), f'https://calendrier.api.gouv.fr/jours-feries/{zone}/{year}.json'))
            for date, name in data.items():
                fr.add(dt.date.fromisoformat(date), name, None if zone == 'metropole' else ['FR-57', 'FR-67', 'FR-68'])
        tables['FR'] = fr.finish()
        for country, holidays in tables.items():
            if not holidays:
                raise ValueError(f'Missing {country} {year}')
            snapshots.append({'country': country, 'year': year, 'fetchedAt': fetched, 'holidays': holidays,
                              'sourceID': REVISION + '-' + country, 'sourceUpdatedAt': None})
    snapshots.sort(key=lambda item: (item['country'], item['year']))
    output = json.dumps(snapshots, ensure_ascii=False, indent=2) + '\n'
    (RESOURCES / 'RegionalHolidays.json').write_text(output)
    (RESOURCES / 'RegionalHolidays-Retrieval.json').write_text(json.dumps({
        'sourceRevision': REVISION, 'compiledAt': now.isoformat(), 'supportedYears': list(YEARS),
        'capturedOfficialResponses': captured, 'snapshotSHA256': hashlib.sha256(output.encode()).hexdigest(),
        'method': 'Independent statutory-date compilation and normalization of the identified official open-data responses. No third-party calendar library or hosted holiday aggregator is used.',
        'scope': 'Reference calendars for supported city presets; statutory employment entitlements depend on the applicable jurisdiction, employment agreement and working pattern. Partial-day holidays are not modeled as full-day public holidays.'
    }, ensure_ascii=False, indent=2) + '\n')
    print([(item['country'], item['year'], len(item['holidays'])) for item in snapshots])


if __name__ == '__main__':
    main()
