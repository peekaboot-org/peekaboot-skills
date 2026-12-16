package com.example.shop;

import jakarta.servlet.http.HttpServletRequest;
import jakarta.servlet.http.HttpServletResponse;
import java.util.Map;
import org.springframework.stereotype.Controller;
import org.springframework.validation.BindingResult;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.servlet.View;

@Controller
class OrderFormController {

    @GetMapping("/orders/new")
    View orderForm(OrderForm form, BindingResult errors) {
        // A plain View keeps the app free of a template engine. The form renders again either way.
        return new OrderFormView(errors.getErrorCount());
    }

    public static class OrderForm {

        private int quantity = 1;

        public int getQuantity() {
            return quantity;
        }

        public void setQuantity(int quantity) {
            this.quantity = quantity;
        }
    }

    private record OrderFormView(int errorCount) implements View {

        @Override
        public String getContentType() {
            return "text/plain;charset=UTF-8";
        }

        @Override
        public void render(Map<String, ?> model, HttpServletRequest request,
                HttpServletResponse response) throws Exception {
            response.setContentType(getContentType());
            response.getWriter().write("Order form, " + errorCount + " errors\n");
        }
    }
}
