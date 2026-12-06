package states;

#if BROWSER_BUILD
import haxe.Json;
import openfl.utils.Assets;

class ServerModsMenuState extends MusicBeatState
{
	static inline final PAGE_SIZE = 8;
	var modLabels:Array<String>;
	var page:Int = 0;
	var listText:FlxText;
	var controlsText:FlxText;

	override function create()
	{
		super.create();

		var background = new FlxSprite().loadGraphic(Paths.image('menuDesat'));
		background.color = 0xFF493061;
		background.antialiasing = ClientPrefs.data.antialiasing;
		background.screenCenter();
		add(background);

		var panel = new FlxSprite(96, 64).makeGraphic(FlxG.width - 192, FlxG.height - 128, 0xE61D1427);
		add(panel);
		add(makeLabel('Server Mods', 96, 44));
		listText = makeLabel('', 190, 30);
		add(listText);
		controlsText = makeLabel('', FlxG.height - 118, 20);
		add(controlsText);

		modLabels = readServerMods();
		refreshPage();
	}

	static function readServerMods():Array<String>
	{
		var entries:Array<String> = [];
		var packPath = ~/^servermods\/([^\/]+)\/pack\.json$/;
		for (path in Assets.list(TEXT))
		{
			if (!packPath.match(path)) continue;
			var folder = packPath.matched(1);
			var label = folder;
			try
			{
				var pack = Json.parse(Assets.getText(path));
				if (pack.name is String)
				{
					var name = (cast pack.name : String).trim();
					if (name != '' && name != 'Name' && name != folder)
						label = '$name ($folder)';
				}
			}
			catch (error:Dynamic)
			{
				trace('Could not read server mod metadata $path: $error');
			}
			entries.push(label);
		}
		return entries;
	}

	function makeLabel(text:String, y:Float, size:Int):FlxText
	{
		return new FlxText(144, y, FlxG.width - 288, text)
			.setFormat(Paths.font('vcr.ttf'), size, FlxColor.WHITE);
	}

	function refreshPage():Void
	{
		var start = page * PAGE_SIZE;
		listText.text = modLabels.length == 0 ? 'No server mods found.' : modLabels.slice(start, start + PAGE_SIZE).join('\n');
		controlsText.text = modLabels.length > PAGE_SIZE ? 'Up / Down to browse    Back to main menu' : 'Back to main menu';
	}

	override function update(elapsed:Float)
	{
		super.update(elapsed);

		if (controls.BACK)
		{
			persistentUpdate = false;
			FlxG.sound.play(Paths.sound('cancelMenu'));
			MusicBeatState.switchState(new MainMenuState());
			return;
		}

		if (controls.UI_UP_P && page > 0)
		{
			page--;
			refreshPage();
		}
		else if (controls.UI_DOWN_P && (page + 1) * PAGE_SIZE < modLabels.length)
		{
			page++;
			refreshPage();
		}
	}
}
#end
