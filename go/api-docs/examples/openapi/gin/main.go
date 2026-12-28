// Example: openapi/gin - openapi.Router wrapped inside a gin engine.
//
// gin.WrapH adapts a standard HTTP handler to Gin. The mux serves the
// documentation and forwards API requests to the OpenAPI router.
//
// Run from this directory:
//
//	go run .
//	open http://localhost:9093
package main

import (
	"fmt"
	"log"
	"net/http"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/natalie-o-perret/libs/go/api-docs/openapi"
	"github.com/natalie-o-perret/libs/go/api-docs/ui/scalar"
)

type Task struct {
	ID        string    `json:"id"        example:"task_1" readOnly:"true"`
	Title     string    `json:"title"     example:"Buy milk"`
	Status    string    `json:"status"    example:"open"   enum:"open,done"`
	CreatedAt time.Time `json:"createdAt"`
}

type TaskIDParam struct {
	ID string `path:"id" doc:"Task ID"`
}
type ListInput struct {
	Status string `query:"status" doc:"Filter by status" enum:"open,done"`
}
type CreateInput struct {
	Title string `json:"title" example:"Buy milk"`
}

var tasks = []Task{
	{ID: "1", Title: "Buy milk", Status: "open", CreatedAt: time.Now().Add(-1 * time.Hour)},
	{ID: "2", Title: "Write tests", Status: "done", CreatedAt: time.Now().Add(-2 * time.Hour)},
}

func listTasks(_ *http.Request, in *ListInput) (*[]Task, error) {
	var out []Task
	for _, t := range tasks {
		if in.Status == "" || t.Status == in.Status {
			out = append(out, t)
		}
	}
	return &out, nil
}

func getTask(_ *http.Request, in *TaskIDParam) (*Task, error) {
	for _, t := range tasks {
		if t.ID == in.ID {
			return &t, nil
		}
	}
	return nil, openapi.ErrNotFound("task not found")
}

func createTask(_ *http.Request, in *CreateInput) (*Task, error) {
	if in.Title == "" {
		return nil, openapi.ErrBadRequest("title is required")
	}
	t := Task{ID: fmt.Sprintf("%d", len(tasks)+1), Title: in.Title, Status: "open", CreatedAt: time.Now()}
	tasks = append(tasks, t)
	return &t, nil
}

func deleteTask(_ *http.Request, in *TaskIDParam) error {
	for i, t := range tasks {
		if t.ID == in.ID {
			tasks = append(tasks[:i], tasks[i+1:]...)
			return nil
		}
	}
	return openapi.ErrNotFound("task not found")
}

func newRouter() (*gin.Engine, error) {
	api := openapi.New(
		openapi.Info{Title: "Tasks API (gin)", Version: "1.0.0"},
		openapi.WithServer("http://localhost:9093", "Local"),
		openapi.WithSecurityScheme("BearerAuth", openapi.BearerAuth),
	)
	openapi.GETWithInput[ListInput, []Task](api, "/tasks", listTasks,
		openapi.Summary("List tasks"), openapi.Tags("tasks"))
	openapi.POST[CreateInput, Task](api, "/tasks", createTask,
		openapi.Summary("Create a task"), openapi.Tags("tasks"))
	openapi.GETWithInput[TaskIDParam, Task](api, "/tasks/{id}", getTask,
		openapi.Summary("Get a task"), openapi.Tags("tasks"))
	openapi.DELETE[TaskIDParam](api, "/tasks/{id}", deleteTask,
		openapi.Summary("Delete a task"), openapi.Tags("tasks"))

	ui, err := scalar.New(scalar.WithSpecURL("/openapi.json"))
	if err != nil {
		return nil, err
	}

	// Gin's root wildcard would conflict with separate GET routes for the UI.
	// Mount one handler so docs and API routes share the same Gin middleware.
	mux := http.NewServeMux()
	mux.Handle("GET /docs", ui)
	mux.Handle("GET /scalar.js", ui)
	mux.Handle("/", api)

	g := gin.Default()
	g.Any("/*path", gin.WrapH(mux))
	return g, nil
}

func main() {
	g, err := newRouter()
	if err != nil {
		log.Fatal(err)
	}
	log.Println("listening on http://localhost:9093  (docs:/docs  spec:/openapi.json)")
	log.Fatal(g.Run(":9093"))
}
