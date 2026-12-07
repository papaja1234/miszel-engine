package backend;

#if BROWSER_BUILD
import haxe.Json;
import js.Browser;
import lime.app.Future;
import lime.app.Promise;
import openfl.utils.Assets;
import backend.Song.SwagSong;
import flixel.graphics.frames.FlxAtlasFrames;
import objects.Character;
import cutscenes.DialogueBoxPsych;
import psychlua.LuaUtils;
import psychlua.ModchartSprite;
import states.PlayState;

class BrowserLua
{
	static var scripts:Map<String, (String, Dynamic, Dynamic, Dynamic, Dynamic) -> Dynamic> = [];
	static var skipDialogueCountdown:Bool = false;
	static var timers:Map<String, FlxTimer> = [];
	static var sprites:Map<String, FlxSprite> = [];
	static var activeSong:PlayState;
	static var scopedPaths:Array<String> = [];
	static var eventScripts:Map<String, String> = [];
	static var runtimeReady:Future<Bool>;
	static var globalsReady:Future<Bool>;
	static var globalPacks:Array<String> = [];
	static var missingNoteTextures:Map<String, Bool> = [];
	static final chartScript = ~/^servermods\/([^\/]+)\/(custom_notetypes|custom_events)\/([^\/]+)\.lua$/;
	static var compileScript:Dynamic;

	public static function loadGlobalScripts():Void
	{
		if (globalsReady != null) return;
		var files = Assets.list(TEXT);
		globalPacks = readGlobalPacks(files);
		var scriptPath = ~/^servermods\/([^\/]+)\/scripts\/[^\/]+\.lua$/;
		var paths = [for (path in files) if (scriptPath.match(path) && globalPacks.contains(scriptPath.matched(1))) path];
		if (paths.length == 0)
		{
			globalsReady = Future.withValue(true);
			return;
		}
		var promise = new Promise<Bool>();
		globalsReady = promise.future;
		loadRuntime().onComplete(ready -> {
			if (ready)
				for (path in paths) registerScript(path);
			promise.complete(ready);
		});
	}

	public static function prepareForSong(song:SwagSong):Future<Bool>
	{
		var stage = song.stage;
		if (stage == null || stage == '')
			stage = StageData.vanillaSongStage(Paths.formatToSongPath(Song.loadedSongName));
		loadGlobalScripts();
		var needsRuntime = songScriptPaths(song.song, stage, Mods.currentModDirectory).length > 0
			|| Lambda.exists(Assets.list(TEXT), path -> chartScript.match(path)
				&& (chartScript.matched(1) == Mods.currentModDirectory || globalPacks.contains(chartScript.matched(1))));
		return globalsReady.then(ready -> needsRuntime ? loadRuntime() : Future.withValue(ready));
	}

	static function loadRuntime():Future<Bool>
	{
		if (runtimeReady != null) return runtimeReady;
		var promise = new Promise<Bool>();
		runtimeReady = promise.future;

		var document = Browser.document;
		var runtime = document.createScriptElement();
		runtime.src = './lib/fengari/fengari-web.js';
		runtime.onload = _ -> {
			// Fengari's JS bridge passes the receiver before the explicit arguments.
			compileScript = js.Syntax.code("window.fengari.load({0})", "
local _, source, path, readProperty, writeProperty, startTimer, makeSprite, addSprite, addAnimation, playAnimation, fireEvent, transform, dialogue, haxeCode, api = ...
local env = setmetatable({}, {__index = _G})
env._G = env
env.Function_Stop = '##PSYCHLUA_FUNCTIONSTOP'
env.Function_Continue = '##PSYCHLUA_FUNCTIONCONTINUE'
env.getPropertyFromGroup = function(group, index, field) return api(nil, 'groupRead', group, index, field) end
env.setPropertyFromGroup = function(group, index, field, value) return api(nil, 'groupWrite', group, index, field, value) end
for _, name in ipairs({'getSongPosition','addScore','debugPrint','makeGraphic','makeLuaText','setTextSize',
    'setTextAlignment','setTextColor','setTextString','setObjectCamera','addLuaText','removeLuaText','removeLuaSprite'}) do
    env[name] = function(...) return api(nil, name, ...) end
end
env.openRickroll = function() return api(nil, 'openRickroll') end
env.screenWidth = api(nil, 'width')
env.screenHeight = api(nil, 'height')
env.startDialogue = function(file, music) return dialogue(nil, file, music) end
env.runHaxeCode = function(code) return haxeCode(nil, code) end
env.getProperty = function(property) return readProperty(nil, property) end
env.setProperty = function(property, value) return writeProperty(nil, property, value) end
env.runTimer = function(tag, time, loops) return startTimer(nil, tag, time or 1, loops or 1) end
env.makeAnimatedLuaSprite = function(tag, image, x, y, kind)
    return makeSprite(nil, path, tag, image or '', x or 0, y or 0, kind or 'auto')
end
env.makeLuaSprite = function(tag, image, x, y)
    return makeSprite(nil, path, tag, image or '', x or 0, y or 0, nil)
end
env.setScrollFactor = function(tag, x, y) return transform(nil, tag, x, y, false, false) end
env.scaleObject = function(tag, x, y, updateHitbox) return transform(nil, tag, x, y, true, updateHitbox ~= false) end
env.setLuaSpriteScrollFactor = env.setScrollFactor
env.scaleLuaSprite = function(tag, x, y) return env.scaleObject(tag, x, y) end
env.addLuaSprite = function(tag, front) return addSprite(nil, tag, front or false) end
env.addAnimationByPrefix = function(tag, name, prefix, fps, loop)
    return addAnimation(nil, tag, name, prefix, fps or 24, loop == nil or loop)
end
env.playAnim = function(tag, name, force, reverse, frame)
    return playAnimation(nil, tag, name, force or false, reverse or false, frame or 0)
end
env.triggerEvent = function(name, value1, value2)
    return fireEvent(nil, name, tostring(value1 == nil and '' or value1), tostring(value2 == nil and '' or value2))
end
env.luaSpriteAddAnimationByPrefix = env.addAnimationByPrefix
env.luaSpritePlayAnimation = env.playAnim
env.objectPlayAnimation = function(tag, name, force, frame) return env.playAnim(tag, name, force, false, frame) end
env.characterPlayAnim = function(tag, name, force)
    tag = tag:lower()
    if tag ~= 'dad' and tag ~= 'gf' and tag ~= 'girlfriend' then tag = 'boyfriend' end
    return env.playAnim(tag, name, force)
end
assert(load(source, '@' .. path, 't', env))()
return function(_, event, first, second, third, fourth)
    if event == 'onUpdate' or event == 'onUpdatePost' or event == 'onCreate' then
        env.botPlay = second
        env.playbackRate = third
    end
    if event == 'onBeatHit' then env.curBeat = first end
    if event == 'onStartCountdown' then
        env.isStoryMode = first
        env.seenCutscene = second
    end
    local callback = env[event]
    if type(callback) ~= 'function' then return end
    if event == 'onCreate' then callback()
    elseif event == 'onStartCountdown' then return callback()
    elseif event == 'onBeatHit' then callback(first, second)
    elseif event == 'onMoveCamera' then callback(first)
    else return callback(first, second, third, fourth) end
end
");
			promise.complete(true);
		};
		runtime.onerror = _ -> {
			Browser.console.error('Could not load the browser Lua runtime.');
			promise.complete(false);
		};
		document.head.appendChild(runtime);
		return runtimeReady;
	}

	static function registerScript(path:String, ?source:String):Void
	{
		try
		{
			var dispatch = compileScript(source ?? Assets.getText(path), path, getProperty, setProperty, runTimer,
				makeSprite, addLuaSprite, addAnimationByPrefix, playAnim, triggerEvent, transformSprite, startDialogue,
				(code:String) -> BrowserHaxe.run(activeSong, path, code),
				(name:String, ?a:Dynamic, ?b:Dynamic, ?c:Dynamic, ?d:Dynamic, ?e:Dynamic) -> api(path, name, a, b, c, d, e));
			scripts.set(path, dispatch);
			if (activeSong != null) callScript(path, dispatch, 'onCreate', null, activeSong.cpuControlled, activeSong.playbackRate);
		}
		catch (error:Dynamic)
		{
			Browser.console.error('Browser Lua script failed to start:', path, error);
		}
	}

	static function songScriptPaths(song:String, stage:String, mod:String):Array<String>
	{
		if (mod == null || mod == '') return [];
		var root = 'servermods/$mod/';
		var paths:Array<String> = [];
		var stageFile = '${root}stages/$stage.lua';
		if (Assets.exists(stageFile, TEXT)) paths.push(stageFile);
		var songFolder = '${root}data/${Paths.formatToSongPath(song)}/';
		for (path in Assets.list(TEXT))
		{
			if (!path.startsWith(songFolder)) continue;
			var name = path.substr(songFolder.length);
			if (!name.contains('/') && name.toLowerCase().endsWith('.lua')) paths.push(path);
		}
		return paths;
	}

	public static function createForSong(game:PlayState):Void
	{
		activeSong = game;
		for (path => dispatch in scripts)
			callScript(path, dispatch, 'onCreate', null, activeSong.cpuControlled, activeSong.playbackRate);
		if (compileScript != null)
		{
			var song = PlayState.SONG;
			scopedPaths = songScriptPaths(song.song, song.stage, Mods.currentModDirectory);
			scopedPaths = scopedPaths.concat(chartScripts(game));
			for (path in scopedPaths) registerScript(path);
		}
	}

	public static function destroyForSong(game:PlayState):Void
	{
		if (activeSong != game) return;
		dispatchGameplay('onDestroy');
		activeSong = null;
		BrowserHaxe.clear();
		skipDialogueCountdown = false;
		for (timer in timers) timer.cancel();
		timers.clear();
		for (sprite in sprites)
		{
			game.remove(sprite, true);
			sprite.destroy();
		}
		sprites.clear();
		for (path in scopedPaths) scripts.remove(path);
		scopedPaths = [];
		eventScripts.clear();
	}

	static function makeSprite(path:String, tag:String, image:String, x:Float, y:Float, kind:Null<String>):Bool
	{
		if (activeSong == null || tag == null || tag == '' || !Math.isFinite(x) || !Math.isFinite(y)) return false;
		tag = tag.replace('.', '');
		if (tag == '') return false;
		var sprite = new ModchartSprite(x, y);
		if (image != '')
		{
			try
			{
				var atlas = path.split('/').slice(0, 2).join('/') + '/images/' + image;
				if (kind == null)
				{
					var id = atlas + '.png';
					if (!Assets.exists(id, IMAGE))
					{
						for (asset in Assets.list(IMAGE))
						{
							if (asset.toLowerCase() != id.toLowerCase()) continue;
							id = asset;
							break;
						}
					}
					var graphic = Assets.exists(id, IMAGE)
						? Paths.cacheBitmap(id, null, Assets.getBitmapData(id))
						: Paths.image(image);
					if (graphic != null) sprite.loadGraphic(graphic);
				}
				else if (Assets.exists(atlas + '.png', IMAGE))
				{
					var graphic = Paths.cacheBitmap(atlas + '.png', null, Assets.getBitmapData(atlas + '.png'));
					kind = kind.toLowerCase().replace(' ', '');
					sprite.frames = switch (kind)
					{
						case 'aseprite' | 'ase' | 'json' | 'jsoni8': FlxAtlasFrames.fromAseprite(graphic, atlas + '.json');
						case 'packer' | 'packeratlas' | 'pac': FlxAtlasFrames.fromSpriteSheetPacker(graphic, atlas + '.txt');
						case 'sparrow' | 'sparrowatlas' | 'sparrowv2': FlxAtlasFrames.fromSparrow(graphic, atlas + '.xml');
						default:
							if (Assets.exists(atlas + '.xml', TEXT)) FlxAtlasFrames.fromSparrow(graphic, atlas + '.xml');
							else if (Assets.exists(atlas + '.json', TEXT)) FlxAtlasFrames.fromTexturePackerJson(graphic, atlas + '.json');
							else FlxAtlasFrames.fromSpriteSheetPacker(graphic, atlas + '.txt');
					};
				}
				else LuaUtils.loadFrames(sprite, image, kind);
			}
			catch (error:Dynamic)
			{
				Browser.console.warn('Could not load browser Lua sprite atlas:', image, error);
			}
			if (sprite.frames == null || sprite.frames.frames.length == 0)
			{
				sprite.destroy();
				return false;
			}
		}
		var previous = sprites.get(tag);
		if (previous != null)
		{
			activeSong.remove(previous, true);
			previous.destroy();
		}
		sprites.set(tag, sprite);
		return true;
	}

	static function transformSprite(tag:String, x:Float, y:Float, scale:Bool, updateHitbox:Bool):Bool
	{
		var sprite = sprites.get(tag);
		if (sprite == null || !Math.isFinite(x) || !Math.isFinite(y)) return false;
		if (scale)
		{
			sprite.scale.set(x, y);
			if (updateHitbox) sprite.updateHitbox();
		}
		else sprite.scrollFactor.set(x, y);
		return true;
	}

	static function addLuaSprite(tag:String, front:Bool):Bool
	{
		var sprite = sprites.get(tag);
		if (activeSong == null || sprite == null) return false;
		if (activeSong.members.contains(sprite)) return true;
		var position = activeSong.members.length;
		if (!front)
		{
			for (group in [activeSong.gfGroup, activeSong.dadGroup, activeSong.boyfriendGroup])
			{
				var index = activeSong.members.indexOf(group);
				if (index >= 0 && index < position) position = index;
			}
		}
		activeSong.insert(position, sprite);
		return true;
	}

	static function animationTarget(tag:String):FlxSprite
	{
		if (activeSong == null) return null;
		var sprite:FlxSprite = sprites.get(tag);
		return sprite ?? switch (tag)
		{
			case 'dad': activeSong.dad;
			case 'gf' | 'girlfriend': activeSong.gf;
			case 'bf' | 'boyfriend': activeSong.boyfriend;
			default: null;
		};
	}

	static function addAnimationByPrefix(tag:String, name:String, prefix:String, fps:Float, loop:Bool):Bool
	{
		var sprite = animationTarget(tag);
		if (sprite?.frames == null || name == null || name == '' || prefix == null || !Math.isFinite(fps) || fps < 0) return false;
		sprite.animation.addByPrefix(name, prefix, fps, loop);
		if (sprite.animation.getByName(name) == null) return false;
		if (sprite.animation.curAnim == null) playAnim(tag, name, true, false, 0);
		return true;
	}

	static function playAnim(tag:String, name:String, force:Bool, reverse:Bool, frame:Int):Bool
	{
		var sprite = animationTarget(tag);
		if (sprite == null) return false;
		if (sprite is Character)
		{
			var character:Character = cast sprite;
			if (!character.hasAnimation(name)) return false;
			character.playAnim(name, force, reverse, frame);
		}
		else
		{
			if (sprite.animation.getByName(name) == null) return false;
			sprite.animation.play(name, force, reverse, frame);
		}
		return true;
	}

	static function triggerEvent(name:String, value1:String, value2:String):Bool
	{
		if (activeSong == null || name == null || name == '') return false;
		activeSong.triggerEvent(name, value1, value2, Conductor.songPosition);
		return true;
	}

	static function runTimer(tag:Dynamic, time:Dynamic, loops:Dynamic):Dynamic
	{
		if (activeSong == null || !(tag is String) || tag == ''
			|| !(time is Float) || !Math.isFinite(time) || time <= 0 || !(loops is Int) || loops < 0)
			return false;

		var key = 'timer_$tag';
		timers.get(key)?.cancel();
		var timer = new FlxTimer();
		timers.set(key, timer);
		timer.start(Math.max(0.001, time), completed -> {
			if (timers.get(key) != completed) return;
			if (completed.finished) timers.remove(key);
			for (path => dispatch in scripts)
				callScript(path, dispatch, 'onTimerCompleted', tag, completed.loops, completed.loopsLeft);
		}, loops);
		return key;
	}

	static function chartScripts(game:PlayState):Array<String>
	{
		var types:Map<String, Bool> = [];
		var events:Map<String, Bool> = [];
		for (note in game.unspawnNotes) types.set(note.noteType, true);
		for (event in game.eventNotes) events.set(event.event, true);
		var files = Assets.list(TEXT);
		var result:Array<String> = [];
		var loaded:Map<String, Bool> = [];
		for (pack in [Mods.currentModDirectory].concat(globalPacks))
		{
			for (file in files)
			{
				if (!chartScript.match(file) || chartScript.matched(1) != pack) continue;
				var folder = chartScript.matched(2);
				var name = chartScript.matched(3);
				if (folder == 'custom_events' && !eventScripts.exists(name))
					eventScripts.set(name, file);
				var key = '$folder/$name';
				if (loaded.exists(key) || !(folder == 'custom_notetypes' ? types : events).exists(name)) continue;
				loaded.set(key, true);
				result.push(file);
			}
		}
		return result;
	}

	public static function dispatchGameplay(event:String, ?first:Dynamic, ?second:Dynamic, ?third:Dynamic, ?fourth:Dynamic):Bool
	{
		if (activeSong == null) return false;
		var stop = false;
		for (path => dispatch in scripts)
			if (callScript(path, dispatch, event, first, second, third, fourth) == LuaUtils.Function_Stop) stop = true;
		return stop;
	}

	public static function update(event:String, elapsed:Float):Void
	{
		if (activeSong != null)
			dispatchGameplay(event, elapsed, activeSong.cpuControlled, activeSong.playbackRate);
	}

	static function group(name:String):Array<Dynamic>
	{
		return switch (name)
		{
			case 'notes': cast activeSong.notes.members;
			case 'unspawnNotes': cast activeSong.unspawnNotes;
			case 'playerStrums': cast activeSong.playerStrums.members;
			case 'eventNotes': cast activeSong.eventNotes;
			default: null;
		};
	}

	static function groupProperty(path:String, name:String, index:Int, field:String, write:Bool, value:Dynamic):Dynamic
	{
		var members = group(name);
		var item = members == null ? null : members[index];
		if (item == null) return write ? false : null;
		if (field == 'rgbShader.enabled' && item is objects.Note)
		{
			var note:objects.Note = cast item;
			if (write && note.rgbShader != null && (value is Bool)) note.rgbShader.enabled = value;
			return note.rgbShader?.enabled;
		}
		switch (field)
		{
			case 'event' | 'value1' | 'value2' | 'rating' | 'mustPress' | 'isSustainNote' | 'noteData' | 'wasGoodHit'
				| 'noteType' | 'sustainLength' | 'width':
				return write ? false : Reflect.getProperty(item, field);
			case 'x' | 'y' | 'angle' | 'alpha' | 'visible' | 'strumTime' | 'hitCausesMiss' | 'ignoreNote' | 'lowPriority'
				| 'blockHit' | 'earlyHitMult' | 'lateHitMult' | 'hitHealth' | 'missHealth' | 'multAlpha' | 'multSpeed'
				| 'offsetAngle' | 'texture':
				if (!write) return Reflect.getProperty(item, field);
				if (field == 'texture' && item is objects.Note && (value is String))
				{
					var note:objects.Note = cast item;
					var owner = path.split('/')[1];
					if (note.setBrowserTexture(value, owner)) return true;
					for (pack in globalPacks)
						if (pack != owner && note.setBrowserTexture(value, pack)) return true;
					var key = '$owner:$value';
					if (!missingNoteTextures.exists(key))
					{
						missingNoteTextures.set(key, true);
						Browser.console.warn('Could not find custom note texture', value, 'requested by', path);
					}
					return false;
				}
				var old = Reflect.getProperty(item, field);
				if ((old is Bool) && (value is Bool) || (old is Float) && (value is Float) && Math.isFinite(value))
				{
					Reflect.setProperty(item, field, value);
					return true;
				}
			default:
		}
		return write ? false : null;
	}

	static function api(path:String, name:String, a:Dynamic, b:Dynamic, c:Dynamic, d:Dynamic, e:Dynamic):Dynamic
	{
		if (name == 'width') return FlxG.width;
		if (name == 'height') return FlxG.height;
		if (name == 'debugPrint') { Browser.console.log(a); return null; }
		if (activeSong == null) return null;
		var sprite = sprites.get(a);
		var text:FlxText = (sprite is FlxText) ? cast sprite : null;
		switch (name)
		{
			case 'groupRead' | 'groupWrite': return groupProperty(path, a, b, c, name == 'groupWrite', d);
			case 'getSongPosition': return Conductor.songPosition;
			case 'openRickroll': return activeSong.openBrowserRickroll();
			case 'addScore':
				activeSong.songScore += Std.int(a);
				activeSong.RecalculateRating(false, false);
			case 'makeGraphic':
				if (sprite != null && b > 0 && c > 0 && b <= 4096 && c <= 4096)
					sprite.makeGraphic(b, c, CoolUtil.colorFromString(d));
			case 'makeLuaText':
				if (sprite != null)
				{
					activeSong.remove(sprite, true);
					sprite.destroy();
				}
				var label = new FlxText(d, e, FlxMath.bound(c, 0, 4096), b);
				label.scrollFactor.set();
				label.cameras = [activeSong.camHUD];
				sprites.set(a, label);
			case 'setTextSize': if (text != null) text.size = Std.int(FlxMath.bound(b, 1, 256));
			case 'setTextAlignment': if (text != null) text.alignment = b;
			case 'setTextColor': if (text != null) text.color = CoolUtil.colorFromString(b);
			case 'setTextString': if (text != null) text.text = b;
			case 'setObjectCamera':
				if (sprite != null && b == 'hud') sprite.cameras = [activeSong.camHUD];
			case 'addLuaText': return addLuaSprite(a, true);
			case 'removeLuaText' | 'removeLuaSprite':
				if (sprite != null)
				{
					activeSong.remove(sprite, true);
					if (b != false)
					{
						sprites.remove(a);
						sprite.destroy();
					}
				}
			default: return false;
		}
		return true;
	}

	static function getProperty(property:String):Dynamic
	{
		var hud = PlayState.instance?.camHUD;
		if (hud == null) return js.Syntax.code("undefined");
		var parts = property.split('.');
		if (parts.length == 2)
		{
			if (parts[1] == 'length' && activeSong != null)
			{
				if (parts[0] == 'playerStrums') return activeSong.playerStrums.length;
				var members = group(parts[0]);
				if (members != null) return members.length;
			}
			var sprite = sprites.get(parts[0]);
			if (sprite != null && ['height', 'y', 'alpha', 'visible'].contains(parts[1]))
				return Reflect.getProperty(sprite, parts[1]);
		}
		return switch (property)
		{
			case 'camHUD.alpha': hud.alpha;
			case 'camHUD.visible': hud.visible;
			case 'inCutscene': activeSong?.inCutscene;
			case 'health': activeSong?.health;
			case 'combo': activeSong?.combo;
			case 'paused': activeSong?.paused;
			case 'endingSong': activeSong?.endingSong;
			case 'songSpeed': activeSong?.songSpeed;
			case 'camFollow.x': activeSong?.camFollow?.x;
			case 'camFollow.y': activeSong?.camFollow?.y;
			default: js.Syntax.code("undefined");
		};
	}

	static function setProperty(property:String, value:Dynamic):Bool
	{
		var hud = PlayState.instance?.camHUD;
		if (hud == null) return false;
		var parts = property.split('.');
		var sprite = parts.length == 2 ? sprites.get(parts[0]) : null;
		if (sprite != null)
		{
			if (parts[1] == 'visible' && (value is Bool)) sprite.visible = value;
			else if (parts[1] == 'alpha' && (value is Float) && Math.isFinite(value)) sprite.alpha = FlxMath.bound(value, 0, 1);
			else if (parts[1] == 'y' && (value is Float) && Math.isFinite(value)) sprite.y = value;
			else return false;
			return true;
		}
		switch (property)
		{
			case 'camHUD.alpha':
				if (!(value is Float) || !Math.isFinite(value)) return false;
				hud.alpha = FlxMath.bound(value, 0, 1);
			case 'camHUD.visible':
				if (!(value is Bool)) return false;
				hud.visible = value;
			case 'inCutscene':
				if (activeSong == null || !(value is Bool)) return false;
				activeSong.inCutscene = value;
			case 'health' | 'combo' | 'songSpeed':
				if (activeSong == null || !(value is Float) || !Math.isFinite(value)) return false;
				switch (property)
				{
					case 'health': activeSong.health = value;
					case 'combo': activeSong.combo = Std.int(value);
					case 'songSpeed': if (value > 0) activeSong.songSpeed = value;
				}
			case 'camFollow.x' | 'camFollow.y':
				var camera = activeSong?.camFollow;
				if (camera == null || !(value is Float) || !Math.isFinite(value)) return false;
				if (property == 'camFollow.x') camera.x = value;
				else camera.y = value;
			default:
				return false;
		}
		return true;
	}

	static function readGlobalPacks(assets:Array<String>):Array<String>
	{
		var packPath = ~/^servermods\/([^\/]+)\/pack\.json$/;
		var packs:Array<String> = [];
		for (path in assets)
		{
			if (!packPath.match(path)) continue;
			try
			{
				var pack = Json.parse(Assets.getText(path));
				if (pack != null && (pack.runsGlobally is Bool) && pack.runsGlobally)
					packs.push(packPath.matched(1));
			}
			catch (error:Dynamic)
			{
				Browser.console.warn('Could not read server mod metadata:', path, error);
			}
		}
		packs.sort(Reflect.compare);
		return packs;
	}

	public static function onBeatHit(beat:Int, song:String):Void
	{
		for (path => dispatch in scripts)
			callScript(path, dispatch, 'onBeatHit', beat, song);
	}

	public static function onEvent(name:String, value1:String, value2:String, strumTime:Float):Void
	{
		if (activeSong == null) return;
		var script = eventScripts.get(name);
		if (script != null && !scopedPaths.contains(script))
		{
			scopedPaths.push(script);
			registerScript(script);
		}
		for (path => dispatch in scripts)
			callScript(path, dispatch, 'onEvent', name, value1, value2, strumTime);
	}

	public static function onMoveCamera(focus:String):Void
	{
		if (activeSong == null) return;
		for (path => dispatch in scripts)
			callScript(path, dispatch, 'onMoveCamera', focus);
	}

	public static function onNoteHit(event:String, index:Int, direction:Int, noteType:String, sustain:Bool):Void
	{
		for (path => dispatch in scripts)
			callScript(path, dispatch, event, index, direction, noteType, sustain);
	}

	public static function onStartCountdown(seenCutscene:Bool):Bool
	{
		if (skipDialogueCountdown)
		{
			skipDialogueCountdown = false;
			return false;
		}
		var stop = false;
		for (path => dispatch in scripts)
			if (callScript(path, dispatch, 'onStartCountdown', PlayState.isStoryMode, seenCutscene) == LuaUtils.Function_Stop)
				stop = true;
		return stop;
	}

	public static function onDialogueLine(event:String, count:Int):Void
	{
		for (path => dispatch in scripts)
			callScript(path, dispatch, event, count);
	}

	static function startDialogue(file:String, music:Null<String>):Bool
	{
		var game = activeSong;
		if (game == null || game.psychDialogue != null || file == null || file == '') return false;
		var folder = Paths.formatToSongPath(Song.loadedSongName);
		try
		{
			var path = Paths.getPath('data/$folder/$file.json', TEXT);
			var localized = Paths.getPath('data/$folder/${file}_${ClientPrefs.data.language}.json', TEXT);
			if (Assets.exists(localized, TEXT)) path = localized;
			if (!Assets.exists(path, TEXT)) throw 'Dialogue file not found';
			var data = DialogueBoxPsych.parseDialogue(path);
			if (data?.dialogue == null || data.dialogue.length == 0) throw 'Dialogue has no lines';
			var intro = music == null || music == '' ? null : Paths.getSoundPath('music/$music', null, true);
			function open(?track:String)
			{
				if (activeSong != game || game.psychDialogue != null) return;
				try game.startDialogue(data, track)
				catch (error:Dynamic) resumeAfterDialogueFailure(game, file, error);
			}
			if (intro != null && Assets.exists(intro, SOUND))
				Assets.loadSound(intro, false).onComplete(sound -> {
					if (activeSong != game) return;
					if (sound != null) Paths.currentTrackedSounds.set(intro, sound);
					open(sound == null ? null : music);
				}).onError(_ -> open());
			else open();
			return true;
		}
		catch (error:Dynamic)
		{
			resumeAfterDialogueFailure(game, file, error);
			return false;
		}
	}

	static function resumeAfterDialogueFailure(game:PlayState, file:String, error:Dynamic):Void
	{
		Browser.console.warn('Could not start browser dialogue', file, error);
		new FlxTimer().start(0.001, _ -> {
			if (activeSong != game || game.psychDialogue != null) return;
			if (game.endingSong) game.endSong();
			else
			{
				skipDialogueCountdown = true;
				game.startCountdown();
			}
		});
	}

	static function callScript(path:String, dispatch:(String, Dynamic, Dynamic, Dynamic, Dynamic) -> Dynamic, event:String,
		?first:Dynamic, ?second:Dynamic, ?third:Dynamic, ?fourth:Dynamic):Dynamic
	{
		try
		{
			return dispatch(event, first, second, third, fourth);
		}
		catch (error:Dynamic)
		{
			scripts.remove(path);
			Browser.console.error('Browser Lua callback failed:', path, event, error);
			return null;
		}
	}
}
#end
