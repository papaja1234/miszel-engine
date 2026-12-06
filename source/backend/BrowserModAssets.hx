package backend;

#if BROWSER_BUILD
import haxe.Json;
import lime.app.Future;
import lime.app.Promise;
import lime.net.HTTPRequest;
import lime.utils.AssetLibrary;
import lime.utils.AssetType;
import lime.utils.Assets;
using Lambda;

@:access(lime.utils.AssetLibrary)
class BrowserModAssets
{
	public static function load():Future<Bool>
	{
		var ready = new Promise<Bool>();
		var request = new HTTPRequest<String>();
		var timeout = js.Browser.window.setTimeout(() -> ready.complete(false), 3500);
		request.load('./servermods-index.json').onComplete(text -> {
			js.Browser.window.clearTimeout(timeout);
			if (ready.future.isComplete) return;
			try
			{
				var files = Json.parse(text);
				if (!(files is Array))
				{
					ready.complete(false);
					return;
				}
				register(cast files, ready);
			}
			catch (error:Dynamic)
			{
				js.Browser.console.warn('Could not read the server mod index', error);
				ready.complete(false);
			}
		}).onError(_ -> {
			js.Browser.window.clearTimeout(timeout);
			ready.complete(false);
		});
		return ready.future;
	}

	static function register(files:Array<Dynamic>, ready:Promise<Bool>):Void
	{
		var library = Assets.getLibrary('default');
		var pending = 1;
		function complete()
		{
			if (--pending == 0) ready.complete(true);
		}

		for (id in [for (id in library.types.keys()) if (id.startsWith('servermods/')) id])
			remove(library, id);

		for (file in files)
		{
			if (!(file is String)) continue;
			var id:String = file;
			var parts = id.split('/');
			if (parts.length < 3 || parts[0] != 'servermods'
				|| parts.exists(part -> part == '' || part == '.' || part == '..' || part.contains('\\')))
				continue;

			var type:AssetType = switch (haxe.io.Path.extension(id).toLowerCase())
			{
				case 'json' | 'xml' | 'txt' | 'lua' | 'lang': TEXT;
				case 'png' | 'jpg' | 'jpeg' | 'webp': IMAGE;
				case 'mp3' | 'ogg' | 'wav': SOUND;
				case 'mp4' | 'webm': BINARY;
				default: continue;
			};
			library.paths.set(id, [for (part in parts) StringTools.urlEncode(part)].join('/'));
			library.types.set(id, type);
			if (type != TEXT && type != IMAGE) continue;

			pending++;
			function failed(error:Dynamic)
			{
				remove(library, id);
				js.Browser.console.warn('Could not load server mod asset', id, error);
				complete();
			}
			if (type == TEXT)
				library.loadText(id).onComplete(value -> {
					library.cachedText.set(id, value);
					complete();
				}).onError(failed);
			else
				library.loadImage(id).onComplete(value -> {
					library.cachedImages.set(id, value);
					complete();
				}).onError(failed);
		}
		complete();
	}

	static function remove(library:AssetLibrary, id:String):Void
	{
		library.types.remove(id);
		library.paths.remove(id);
		library.cachedBytes.remove(id);
		library.cachedText.remove(id);
		library.cachedImages.remove(id);
	}
}
#end
