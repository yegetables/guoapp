package core

import (
	"context"
	"errors"
	"os"
	"strings"
	"time"
)

func (engine *nativeEngine) moduleProbe(input nativeInput) (any, error) {
	source := strings.TrimSpace(input.Source)
	if source == "" {
		return nil, errors.New("站源无效")
	}
	provider, ok := engine.downloader.provider(source)
	if !ok {
		return nil, errors.New("站源未加载，请先在模块页启用")
	}
	ctx, cancel := context.WithTimeout(context.Background(), 60*time.Second)
	defer cancel()
	switch strings.TrimSpace(input.Command) {
	case "categories":
		items, err := provider.Categories(ctx, false)
		return map[string]any{"items": items}, err
	case "catalog":
		if !ValidNativeCategory(source, strings.TrimSpace(input.Category)) {
			return nil, errors.New("分类无效")
		}
		page := input.Page
		if page < 1 {
			page = 1
		}
		items, more, err := provider.CatalogPage(ctx, page, input.Category)
		if err == nil {
			engine.rememberCatalog(source, items)
		}
		return map[string]any{"items": items, "hasMore": more, "page": page}, err
	case "search":
		searcher, ok := providerAs[Searcher](provider)
		if !ok {
			return nil, errors.New("站源不支持搜索")
		}
		page := input.Page
		if page < 1 {
			page = 1
		}
		items, more, err := searcher.Search(ctx, page, input.Query)
		return map[string]any{"items": items, "hasMore": more, "page": page}, err
	case "detail":
		item := strings.TrimSpace(input.Item)
		if item == "" {
			return nil, errors.New("需要 item")
		}
		drama, chapters, err := provider.Detail(ctx, item)
		if err == nil && coverText(drama.Cover) == "" {
			if cover := engine.cachedCover(drama); cover != "" {
				drama.Cover = cover
			}
		}
		return map[string]any{"drama": drama, "chapters": chapters}, err
	case "cover":
		item := strings.TrimSpace(input.Item)
		if item == "" {
			return nil, errors.New("需要 item")
		}
		drama, _, detailErr := provider.Detail(ctx, item)
		if detailErr != nil {
			return nil, detailErr
		}
		library := NativeNormalize(drama)
		cover := strings.TrimSpace(library.Cover)
		if cover == "" {
			return map[string]any{"cover": "", "error": "站源未返回封面"}, nil
		}
		path, err := engine.covers.load(ctx, library, true)
		size := int64(0)
		if info, statErr := os.Stat(path); statErr == nil {
			size = info.Size()
		}
		return map[string]any{"cover": cover, "path": path, "size": size}, err
	case "playback":
		item := strings.TrimSpace(input.Item)
		episode := strings.TrimSpace(input.Episode)
		if item == "" || episode == "" {
			return nil, errors.New("需要 item 与 episode")
		}
		chapter := Chapter{ID: ProviderChapterID(source, item, episode), VideoURL: episode}
		if _, chapters, detailErr := provider.Detail(ctx, item); detailErr == nil {
			for _, candidate := range chapters {
				if candidate.ID == episode || candidate.VideoURL == episode {
					chapter = candidate
					break
				}
			}
		}
		media, err := provider.ResolveMedia(ctx, Task{
			DramaID: ProviderDramaID(source, item),
			Chapter: chapter,
		})
		return map[string]any{
			"url":            media.URL,
			"referer":        media.Referer,
			"playlist":       media.Playlist,
			"quality":        media.Quality,
			"durationMs":     media.Duration.Milliseconds(),
			"hasCredentials": media.Credentials != nil,
		}, err
	default:
		return nil, errors.New("不支持的调试命令")
	}
}

func coverText(value any) string {
	text, ok := value.(string)
	if !ok {
		return ""
	}
	return strings.TrimSpace(text)
}

// cachedCover 用列表缓存的封面补全详情接口没返回封面的站源。
func (engine *nativeEngine) cachedCover(drama Drama) string {
	id := strings.TrimSpace(drama.ID)
	sourceID := strings.TrimSpace(drama.SourceID)
	if id == "" && sourceID == "" {
		return ""
	}
	engine.mu.Lock()
	defer engine.mu.Unlock()
	for _, list := range engine.catalogs {
		for index := range list {
			entry := list[index]
			if id != "" {
				if entry.ID != id {
					continue
				}
			} else if sourceID == "" || entry.SourceID != sourceID {
				continue
			}
			if cover := strings.TrimSpace(entry.Cover); cover != "" {
				return cover
			}
		}
	}
	return ""
}

// rememberCatalog 把调试时拉到的列表放进内存缓存，供详情回填封面使用。
func (engine *nativeEngine) rememberCatalog(source string, items []Drama) {
	library := make([]LibraryDrama, 0, len(items))
	for _, item := range items {
		library = append(library, NativeNormalize(item))
	}
	engine.mu.Lock()
	engine.catalogs[source] = mergeNativeCatalog(engine.catalogs[source], library)
	engine.mu.Unlock()
}
